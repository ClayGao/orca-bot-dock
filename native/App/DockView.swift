import SwiftUI

struct DockView: View {
    let dock: Dock
    let store: Store

    var body: some View {
        let stage = dock.stage
        let layout = stage.layout
        let frame = stage.frame
        let grown = smoothstep(0, 0.6, frame.openness) * frame.fade
        ZStack(alignment: .topLeading) {
            grip(stage, frame, layout)
            bodyFill(frame, layout, grown)
            ForEach(layout.slots.indices, id: \.self) { slot in
                let seen = stage.opacity(of: slot) * frame.contentOpacity
                if stage.keeps(slot) {
                    dialog(slot, frame, layout, seen)
                }
            }
            rail(stage, frame, layout)
            handle(frame, layout)
        }
        .frame(width: layout.window.width, height: layout.window.height, alignment: .topLeading)
        .environment(\.colorScheme, .dark)
        .environment(\.openURL, OpenURLAction { Markdown.isWeb($0) ? .systemAction : .discarded })
    }

    private var ink: Color { dock.stage.layout.notch != nil ? Look.notchBody : Look.body }

    @ViewBuilder
    private func bodyFill(_ frame: DockFrame, _ layout: DockLayout, _ grown: Double) -> some View {
        if dock.stage.reduced, frame.openness > 0 {
            BodyShape(frame: frame, layout: layout).fill(ink).shadow(color: .black.opacity(0.30), radius: 28, y: 10 * Look.shadowSign).opacity(frame.fade)
            BodyShape(frame: rest(frame), layout: layout).fill(ink)
        } else {
            BodyShape(frame: frame, layout: layout).fill(ink)
                .shadow(color: .black.opacity(0.16 + 0.14 * grown), radius: 10 + 18 * grown, y: (2 + 8 * grown) * Look.shadowSign)
        }
    }

    private func grip(_ stage: Stage, _ frame: DockFrame, _ layout: DockLayout) -> some View {
        let arc = Path(DockPath(layout: layout).grip(frame))
        let width = Size.gripWidth + 1.5 * stage.grip.value
        return ZStack {
            arc.stroke(Color.white.opacity(0.30), style: StrokeStyle(lineWidth: width + 1.5, lineCap: .round))
            arc.stroke(ink, style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
        .shadow(color: .black.opacity(0.18), radius: 5, y: Look.shadowSign)
        .opacity(stage.gripSeen * smoothstep(0.2, 0.9, frame.out))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func handle(_ frame: DockFrame, _ layout: DockLayout) -> some View {
        if let edge = dock.edge, dock.stage.open != nil {
            let far = edge.far && !edge.low && !edge.high
            let (u, v) = (edge.low ? frame.boxLow + 5 : edge.high ? frame.boxHigh - 5 : frame.boxCenter, edge.far ? frame.boxDepth - 5 : (layout.trayDepth + frame.boxDepth) / 2)
            let flat = layout.isTop == far
            if edge.far != (edge.low || edge.high) {
                Capsule().fill(Color.white.opacity(dock.pulling == nil ? 0.28 : 0.5)).frame(width: flat ? 40 : 4, height: flat ? 4 : 40).position(layout.toWindow(u, v)).allowsHitTesting(false)
            } else {
                Circle().fill(Color.white.opacity(dock.pulling == nil ? 0.28 : 0.5)).frame(width: 7, height: 7)
                    .position(layout.toWindow(edge.low ? frame.boxLow + 12 : frame.boxHigh - 12, frame.boxDepth - 12)).allowsHitTesting(false)
            }
        }
    }

    private func rest(_ frame: DockFrame) -> DockFrame {
        var next = frame
        next.boxDepth = 0
        next.openness = 0
        return next
    }

    private func dialog(_ slot: Int, _ frame: DockFrame, _ layout: DockLayout, _ seen: Double) -> some View {
        let size = layout.isTop
            ? CGSize(width: layout.dialogLength, height: frame.tall)
            : CGSize(width: layout.dialogDepth - layout.trayDepth, height: frame.tall)
        let shift = Tuning.contentShift * (1 - frame.contentOpacity) + frame.sunk
        let middle = layout.toWindow(frame.boxCenter, layout.isTop ? layout.trayDepth + frame.tall / 2 - shift : (layout.trayDepth + layout.dialogDepth) / 2 - shift)
        return DialogView(dock: dock, store: store, id: dock.botID(at: slot))
            .frame(width: size.width, height: size.height)
            .position(middle)
            .frame(width: layout.window.width, height: layout.window.height)
            .clipShape(BodyShape(frame: frame, layout: layout))
            .opacity(seen)
            .allowsHitTesting(dock.stage.open == slot && seen > 0.5)
            .accessibilityHidden(dock.stage.open != slot)
    }

    private func rail(_ stage: Stage, _ frame: DockFrame, _ layout: DockLayout) -> some View {
        let shift = frame.trayLow - layout.trayLow
        return ZStack(alignment: .topLeading) {
            ForEach(layout.slots.indices, id: \.self) { slot in
                if let ring = stage.ring(of: slot, in: frame) {
                    RoundedRectangle(cornerRadius: ring.radius, style: .continuous)
                        .strokeBorder(Color.white.opacity(ring.opacity), lineWidth: ring.line)
                        .frame(width: 2 * ring.half, height: 2 * ring.half)
                        .position(layout.toWindow(ring.center, ring.depth))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            ForEach(layout.slots.indices, id: \.self) { slot in
                let bot = dock.botID(at: slot).flatMap(store.bot)
                let lift = stage.lifts.indices.contains(slot) ? stage.lifts[slot].value : 0
                let chosen = stage.chosen(slot, in: frame)
                let dim = stage.presence.count > 1 ? 1 - 0.38 * smoothstep(0.2, 0.8, frame.openness) * frame.fade * (1 - chosen) * (1 - lift) : 1
                Button { dock.click(slot: slot) } label: {
                    RailAvatar(bot: bot, size: layout.avatar, words: store.words, compact: layout.isTop, dimmed: store.phase == .closed || bot?.away == true)
                }
                .buttonStyle(.plain)
                .opacity(dim)
                .scaleEffect(1 + Tuning.liftScale * lift)
                .position(layout.toWindow(layout.slots[slot].center + shift, layout.trayDepth / 2 - frame.sunk))
                .accessibilityLabel(bot.map(store.label) ?? store.words.loading)
                .accessibilityAddTraits(stage.open == slot ? .isSelected : [])
            }
            if let center = layout.labelCenter {
                Text(store.summary)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(store.waiting > 0 ? Look.waiting : Look.soft)
                    .fixedSize()
                    .position(layout.toWindow(center + frame.trayHigh - layout.trayHigh, layout.trayDepth / 2 - frame.sunk))
                    .allowsHitTesting(false)
            }
        }
    }
}

struct RailAvatar: View {
    let bot: Bot?
    let size: Double
    let words: Words
    let compact: Bool
    let dimmed: Bool

    var body: some View {
        AvatarTile(bot: bot, size: size)
            .saturation(dimmed ? 0 : 1)
            .opacity(dimmed ? 0.45 : 1)
            .overlay(alignment: .bottomTrailing) { if let bot, !dimmed, bot.sending ? compact : bot.state != .waiting || compact { dot(bot) } }
            .overlay(alignment: .bottom) { if let bot, !dimmed, bot.sending || bot.state == .waiting, !compact { badge(bot.sending) } }
            .contentShape(Rectangle())
    }

    private func dot(_ bot: Bot) -> some View {
        let size = compact ? 7.0 : 9.0
        return Group { if bot.sending { Circle().fill(Look.sending).frame(width: size, height: size) } else { StateDot(state: bot.state, size: size) } }
            .padding(compact ? 1.5 : 2.5)
            .background(Circle().fill(Look.body))
            .offset(x: compact ? 3 : 4, y: compact ? 3 : 4)
    }

    private func badge(_ sending: Bool) -> some View {
        Text(sending ? words.sendingBadge : words.badge)
            .font(.system(size: 9.5, weight: .bold))
            .foregroundStyle(.black.opacity(0.85))
            .padding(.horizontal, 5)
            .frame(height: 14)
            .background(Capsule().fill(sending ? Look.sending : Look.waiting))
            .padding(2)
            .background(Capsule().fill(Look.body))
            .fixedSize()
            .offset(y: 9.5)
    }
}

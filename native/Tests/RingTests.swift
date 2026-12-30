import AppKit
import SwiftUI

@MainActor
private func dock(_ count: Int = 3, _ place: Placement = .right, notch: Notch? = nil, spot: Double = 0.5, reduced: Bool = false) -> Dock {
    let screen = notch == nil ? desk : CGSize(width: 1512, height: 982)
    return Dock(store: Fixtures.store(Words(chinese: false), bots: count), placement: place, spots: [place: spot], surroundings: Surroundings(screen: screen, notch: notch), reduced: reduced)
}

@MainActor
private func rings(_ dock: Dock) -> [(slot: Int, ring: Ring)] {
    let frame = dock.stage.frame
    return dock.stage.layout.slots.indices.compactMap { slot in dock.stage.ring(of: slot, in: frame).map { (slot, $0) } }
}

@MainActor
private func power(_ dock: Dock, _ slot: Int) -> Double { dock.stage.ring(of: slot, in: dock.stage.frame)?.opacity ?? 0 }

@MainActor
private func only(_ dock: Dock, _ slot: Int, _ strength: Double) -> Bool {
    rings(dock).map(\.slot) == [slot] && abs(power(dock, slot) - strength) < 0.001
}

@MainActor
private func faults(_ dock: Dock) -> [String] {
    let (stage, layout, all) = (dock.stage, dock.stage.layout, rings(dock))
    let body = DockPath(layout: layout).body(stage.frame)
    var found = all.count > 1 ? ["\(all.count) rings"] : []
    for (slot, ring) in all {
        if abs(ring.center - layout.slots[slot].center - stage.frame.trayLow + layout.trayLow) > 1e-9 { found.append("off its tile") }
        let tile = layout.avatar * (1 + Tuning.liftScale * stage.lifts[slot].value) / 2
        let gap = ring.half - ring.line - tile
        if gap < -1e-9 || gap > layout.ringGap + 1e-9 { found.append("gap \(gap)") }
        for (u, v) in [(-1.0, -1.0), (-1, 1), (1, -1), (1, 1)] {
            let at = layout.toWindow(ring.center + u * ring.half, ring.depth + v * ring.half)
            if !body.contains(at) || !CGRect(origin: .zero, size: layout.window).contains(at) { found.append("outside at \(at)") }
        }
    }
    return found
}

@MainActor
private func sweep(_ dock: Dock, from: Int, to: Int, dwell: Double, tick: (Double) -> Void) {
    let (layout, fps) = (dock.stage.layout, 120.0)
    let (a, b) = (layout.slots[from].center, layout.slots[to].center)
    let steps = Int(Double(abs(to - from)) * dwell * fps)
    for n in 0...steps {
        dock.pointer(at: layout.toWindow(a + (b - a) * Double(n) / Double(steps), layout.trayDepth / 2))
        dock.wake()
        dock.step(1 / fps)
        tick(1 / fps)
    }
}

@MainActor
private func selected(_ item: AnyObject) -> [String] {
    let own = item.isAccessibilitySelected?() == true ? [(item.accessibilityLabel?() ?? nil) ?? "?"] : []
    return own + ((item.accessibilityChildren?() ?? nil) ?? []).flatMap { selected($0 as AnyObject) }
}

@MainActor
func ringTests() async {
    await Check.test("resting on a bot gives a soft ring, a click a clear one") {
        let dock = dock()
        Check.that(rings(dock).isEmpty, "no ring at rest")
        dock.rest(on: 1)
        var last = 0.0
        while !dock.stage.still {
            dock.step(1 / 120)
            Check.that(power(dock, 1) >= last - 1e-9 && faults(dock).isEmpty, "only grows: \(faults(dock))")
            last = power(dock, 1)
        }
        Check.that(only(dock, 1, Tuning.ringSoft), "soft: \(rings(dock))")
        let soft = rings(dock)[0].ring
        dock.click(slot: 1)
        while !dock.stage.still {
            dock.step(1 / 120)
            var now = rings(dock)[0].ring
            Check.that(now.opacity >= last - 1e-9, "only gets clearer")
            last = now.opacity
            now.opacity = soft.opacity
            Check.that(now == soft, "a click does not move the ring")
        }
        Check.that(only(dock, 1, Tuning.ringClear), "clear")
        dock.click(slot: 1)
        Check.that(only(dock, 1, Tuning.ringClear), "closing starts from where it was")
        while !dock.stage.still {
            dock.step(1 / 120)
            Check.that(power(dock, 1) <= last + 0.001 && faults(dock).isEmpty, "fades out only: \(last) to \(power(dock, 1)) \(faults(dock))")
            last = power(dock, 1)
        }
        Check.that(rings(dock).isEmpty, "gone when closed")
        dock.rest(on: 0)
        dock.finish()
        Check.that(only(dock, 0, Tuning.ringSoft), "soft again after a click")
        dock.compose(true)
        dock.finish()
        Check.that(only(dock, 0, Tuning.ringClear), "typing keeps the chat, so the ring is clear")
    }

    await Check.test("a switch changes rings on the two tiles only, also when it is turned around") {
        for place in Placement.allCases {
            for turn in [0, 2, 5, 8, 12, 20, 40] {
                let dock = dock(6, place)
                dock.present(0)
                dock.finish()
                dock.present(5)
                var seen: Set<Int> = []
                @MainActor func watch(_ frames: Int) {
                    for _ in 0..<frames {
                        dock.step(1 / 120)
                        seen.formUnion(rings(dock).map(\.slot))
                        Check.that(faults(dock).isEmpty, "\(place) turned after \(turn): \(faults(dock))")
                        let tile = dock.stage.chosen(5, in: dock.stage.frame)
                        Check.that((power(dock, 5) > 0) == (tile > Tuning.ringStart), "\(place) ring and brightness are one motion")
                    }
                }
                watch(turn)
                dock.present(2)
                watch(120)
                Check.that(seen.isSubset(of: [0, 2, 5]), "\(place) crossed \(seen)")
                Check.that(dock.stage.still && only(dock, 2, Tuning.ringClear), "\(place) ends at the third bot")
                dock.close()
                dock.finish()
                Check.that(dock.stage.still && rings(dock).isEmpty, "nothing left to animate")
            }
        }
    }

    await Check.test("a tile that is only passed shows no ring") {
        for place in Placement.allCases {
            for dwell in [0.03, 0.06, 0.1, 0.13, 0.14, 0.16, 0.18, 0.2, 0.22] {
                for opened in [true, false] {
                    let dock = dock(6, place)
                    var now = 100.0
                    dock.clock = { now }
                    if opened {
                        dock.pointer(at: dock.stage.layout.toWindow(dock.stage.layout.slots[0].center, 10))
                        now += 1
                        dock.wake()
                        dock.finish()
                    }
                    var worst = 0.0
                    sweep(dock, from: 0, to: 5, dwell: dwell) { elapsed in
                        now += elapsed
                        worst = max(worst, (1...4).map { power(dock, $0) }.max()!)
                        Check.that(faults(dock).isEmpty, "\(place) \(faults(dock))")
                    }
                    Check.that(worst < 0.02, "\(place) \(dwell) s for each tile, opened \(opened): \(worst)")
                    for _ in 0..<120 {
                        now += 1 / 120
                        dock.wake()
                        dock.step(1 / 120)
                        Check.that((1...4).allSatisfy { power(dock, $0) < 0.02 }, "\(place) \(dwell) after the sweep")
                    }
                    Check.that(only(dock, 5, Tuning.ringSoft), "\(place) \(dwell) the tile it stops on has one")
                }
            }
        }
    }

    await Check.test("a chat that stays open after a pass gets its ring without a jump") {
        let dock = dock(6)
        var now = 100.0
        dock.clock = { now }
        let layout = dock.stage.layout
        @MainActor func rest(_ slot: Int, _ frames: Int) {
            dock.pointer(at: layout.toWindow(layout.slots[slot].center, 20))
            for _ in 0..<frames { now += 1 / 120; dock.wake(); dock.step(1 / 120) }
        }
        rest(0, 120)
        rest(2, 20)
        Check.that(dock.stage.open == 2, "open")
        rest(3, 6)
        Check.that(dock.stage.open == 2 && power(dock, 2) == 0, "held back while the pointer is on another tile")
        dock.pointer(at: layout.toWindow(dock.stage.frame.boxCenter, 200))
        var last = 0.0
        for _ in 0..<120 {
            now += 1 / 120
            dock.wake()
            dock.step(1 / 120)
            Check.that(power(dock, 2) - last < 0.06, "no jump: \(last) to \(power(dock, 2))")
            last = power(dock, 2)
        }
        Check.that(only(dock, 2, Tuning.ringSoft), "the open chat has its ring: \(rings(dock))")
    }

    await Check.test("with reduced motion the ring only fades") {
        let dock = dock(reduced: true)
        dock.present(0)
        dock.finish()
        let half = rings(dock)[0].ring.half
        dock.present(2)
        for _ in 0..<120 {
            dock.step(1 / 120)
            Check.that(faults(dock).isEmpty && rings(dock).allSatisfy { $0.ring.half == half }, "same size all the time")
        }
        Check.that(only(dock, 2, Tuning.ringClear), "on the new tile")
        dock.close()
        dock.step(0.05)
        Check.that(power(dock, 2) < Tuning.ringClear, "fades out")
        dock.finish()
        Check.that(rings(dock).isEmpty, "gone")
    }

    await Check.test("the ring goes with its bot") {
        let first = dock(4)
        first.present(2)
        first.finish()
        first.store.bots.remove(at: 0)
        first.sync()
        Check.that(only(first, 1, Tuning.ringClear), "stays on its bot when another one leaves")
        while !first.stage.still { first.step(1 / 60); Check.that(only(first, 1, Tuning.ringClear) && faults(first).isEmpty, "while the dock settles") }
        first.store.bots.swapAt(1, 2)
        first.sync()
        Check.that(only(first, 2, Tuning.ringClear), "no crossfade when bots change places")
        while !first.stage.still { first.step(1 / 60); Check.that(only(first, 2, Tuning.ringClear), "stays there") }
        first.store.bots.remove(at: 2)
        first.sync()
        Check.that(rings(first).isEmpty && first.stage.open == nil, "leaves with its bot")
        while !first.stage.still { first.step(1 / 60); Check.that(rings(first).isEmpty, "and does not come back on a neighbour") }
        first.present(0)
        first.finish()
        Check.that(only(first, 0, Tuning.ringClear), "the next chat has one")

        let swapped = dock(3)
        swapped.present(1)
        swapped.finish()
        swapped.store.bots[1] = Bot(id: Fixtures.id(777), name: "New", tint: 5)
        swapped.sync()
        Check.that(rings(swapped).isEmpty && swapped.stage.open == nil, "a new bot in the same place does not take the chat or the ring")

        let closing = dock(3)
        closing.present(1)
        closing.finish()
        closing.close()
        closing.step(1 / 60)
        Check.that(power(closing, 1) > 0, "still fading")
        closing.store.bots.swapAt(1, 2)
        closing.sync()
        Check.that(power(closing, 1) == 0 && power(closing, 2) > 0, "a fading ring follows its bot too")
        closing.store.bots.remove(at: 2)
        closing.sync()
        while !closing.stage.still { closing.step(1 / 60); Check.that(rings(closing).isEmpty, "its bot left while it closed") }

        let switching = dock(4)
        switching.present(0)
        switching.finish()
        switching.present(3)
        for _ in 0..<4 { switching.step(1 / 60) }
        switching.store.bots.reverse()
        switching.sync()
        for _ in 0..<60 { switching.step(1 / 60); Check.that(power(switching, 1) + power(switching, 2) == 0 && faults(switching).isEmpty, "list turned around in the middle of a switch") }
        Check.that(only(switching, 0, Tuning.ringClear), "ends on its bot")
    }

    await Check.test("the ring fades inside the dock while it is dragged away") {
        var seen = 0
        for (place, end) in [(Placement.right, CGPoint(x: 900, y: 4)), (.left, CGPoint(x: 900, y: 4)), (.top, CGPoint(x: desk.width - 4, y: 500))] {
            for reduced in [false, true] {
                let dock = dock(3, place, reduced: reduced)
                dock.present(1)
                dock.finish()
                let layout = dock.stage.layout
                let high = layout.toWindow(layout.trayHigh + layout.gripLead, layout.gripLead)
                let origin = layout.origin(on: CGRect(origin: .zero, size: desk))
                let grip = CGPoint(x: origin.x + high.x, y: desk.height - origin.y - layout.window.height + high.y)
                dock.grab(at: grip)
                Check.that(dock.drag != nil, "\(place) is held")
                for n in 1...90 {
                    let t = min(1, Double(n) / 60)
                    dock.drag(to: CGPoint(x: grip.x + (end.x - grip.x) * t, y: grip.y + (end.y - grip.y) * t))
                    dock.step(1 / 60)
                    guard !rings(dock).isEmpty else { continue }
                    seen += 1
                    Check.that(rings(dock).map(\.slot) == [1] && faults(dock).isEmpty, "\(place) reduced \(reduced) frame \(n): \(faults(dock))")
                }
                dock.finish()
                Check.that(rings(dock).isEmpty && dock.placement != place, "\(place) no ring at the new edge")
                dock.drop()
                dock.present(0)
                dock.finish()
                Check.that(only(dock, 0, Tuning.ringClear) && faults(dock).isEmpty, "\(place) back with the next chat")
            }
        }
        Check.that(seen > 15, "\(seen) frames with a ring")
        print("     \(seen) frames with a ring while dragging")
    }

    await Check.test("the ring stays inside the dock and off the other tiles") {
        let notched = Notch(width: 185, height: 32)
        var (frames, spare, apart) = (0, Double.infinity, Double.infinity)
        for (place, notch) in [(Placement.right, nil), (.left, nil), (.top, nil), (.top, notched)] as [(Placement, Notch?)] {
            for count in [1, 2, 3, 5, 8, 12, 20, 30] {
                for spot in [0.5, 0.0, 1.0] {
                    let dock = dock(count, place, notch: notch, spot: spot)
                    @MainActor func watch(_ seconds: Double, _ what: String) {
                        for _ in 0..<Int(seconds * 60) {
                            dock.step(1 / 60)
                            let layout = dock.stage.layout
                            let out = faults(dock)
                            Check.that(out.isEmpty, "\(place) notch \(notch != nil) \(count) bots at \(spot), \(what): \(out)")
                            guard let (_, ring) = rings(dock).first else { continue }
                            frames += 1
                            spare = min(spare, layout.trayDepth / 2 - ring.half)
                        }
                        guard dock.stage.still, let ring = rings(dock).first?.ring, let open = dock.stage.open, count > 1 else { return }
                        for (n, slot) in dock.stage.layout.slots.enumerated() where n != open {
                            let room = abs(slot.center - ring.center) - ring.half - dock.stage.layout.avatar / 2
                            apart = min(apart, room)
                            Check.that(room > 0, "\(place) \(count) bots: touches a neighbour by \(room)")
                        }
                    }
                    for slot in [0, count / 2, count - 1] {
                        dock.stage(hover: slot)
                        dock.present(slot); watch(0.4, "open or switch")
                    }
                    dock.present(0); watch(0.1, "first")
                    dock.present(count - 1); watch(0.12, "last")
                    dock.present(0); watch(1.2, "turned around")
                    if spot == 0.5 { dock.toggleSize(); watch(0.5, "larger") }
                    dock.close(); watch(0.4, "close")
                }
            }
        }
        Check.that(frames > 5000, "\(frames) frames")
        print("     \(frames) frames, at least \(String(format: "%.1f", spare)) pt to the long sides, \(String(format: "%.1f", apart)) pt to the next tile")
    }

    await Check.test("tiles do not move when a chat opens") {
        for place in Placement.allCases {
            let dock = dock(3, place)
            let before = dock.stage.layout.slots.map(\.center)
            let low = dock.stage.frame.trayLow
            dock.present(1)
            for _ in 0..<60 {
                dock.step(1 / 60)
                Check.that(dock.stage.layout.slots.map(\.center) == before && dock.stage.frame.trayLow == low, "\(place)")
            }
        }
    }

    await Check.test("VoiceOver hears which bot is open") {
        let dock = dock()
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: dock.stage.layout.window), styleMask: [.borderless], backing: .buffered, defer: true)
        let host = NSHostingView(rootView: DockView(dock: dock, store: dock.store))
        window.contentView = host
        let set = NSSelectorFromString("accessibilitySetValue:forAttribute:")
        NSApp.perform(set, with: true, with: "AXEnhancedUserInterface")
        @MainActor func settle() async { dock.finish(); host.layoutSubtreeIfNeeded(); try? await Task.sleep(for: .milliseconds(60)); host.layoutSubtreeIfNeeded() }
        await settle()
        Check.that(selected(host).isEmpty, "none: \(selected(host))")
        for slot in [1, 2] {
            dock.present(slot)
            await settle()
            Check.that(selected(host) == [dock.store.label(dock.store.bots[slot])], "\(slot): \(selected(host))")
        }
        dock.close()
        await settle()
        Check.that(selected(host).isEmpty, "none after closing: \(selected(host))")
        Check.that(!window.isVisible, "never on screen")
    }
}

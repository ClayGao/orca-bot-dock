import AppKit
import Observation

enum Sheet: Equatable {
    case chats, options, item
}

struct Surroundings: Equatable {
    var screen: CGSize
    var notch: Notch?
    var displays: [String] = []
    var display: Int?
}

enum Part {
    case header, talk, ask, composer, sheet
}

struct Drag: Equatable {
    var point: CGPoint
    var lead: Double
    var moved = false
}

@MainActor
@Observable
final class Dock {
    private(set) var stage: Stage
    private(set) var sheet: Sheet?
    private(set) var lastSheet = Sheet.chats
    private(set) var placement: Placement
    private(set) var surroundings: Surroundings
    private(set) var ids: [String] = []
    private(set) var drag: Drag?
    private(set) var spots: [Placement: Double]
    private(set) var size: CGSize?
    private(set) var edge: Edges?
    private(set) var pulling: Edges?
    private(set) var offered = false
    private var usual: CGSize
    @ObservationIgnored private var roomy: CGSize?
    @ObservationIgnored private var zoneNow = Zone.outside

    @ObservationIgnored let store: Store
    @ObservationIgnored private var heights: [String: [Part: Double]] = [:]
    @ObservationIgnored private var measuredChat: [String: ChatRef] = [:]
    @ObservationIgnored private var held: (key: String, height: Double)?
    @ObservationIgnored var intent = Intent() {
        didSet {
            guard intent.open != nil, intent.pinned != (stage.firm.target > 0.5) else { return }
            stage.hold(intent.pinned)
            onMotion()
        }
    }
    @ObservationIgnored var clock: () -> Double = { ProcessInfo.processInfo.systemUptime }
    @ObservationIgnored var onMotion: () -> Void = {}
    @ObservationIgnored var onRelease: () -> Void = {}
    @ObservationIgnored var onPlace: (Placement, [Placement: Double]) -> Void = { _, _ in }
    @ObservationIgnored var onSize: (CGSize?, CGSize) -> Void = { _, _ in }
    @ObservationIgnored var onDisplay: (Int?) -> Void = { _ in }
    @ObservationIgnored var onHide: () -> Void = {}
    @ObservationIgnored var onOpenOrca: () -> Void = {}
    @ObservationIgnored var onWake: (Double?) -> Void = { _ in }

    var words: Words { store.words }

    init(store: Store, placement: Placement, spots: [Placement: Double] = [:], size: CGSize? = nil, usual: CGSize = Size.large, surroundings: Surroundings, reduced: Bool = false, shown: Bool = true) {
        self.store = store
        self.placement = placement
        self.surroundings = surroundings
        self.spots = spots
        self.size = size
        self.usual = usual
        ids = store.bots.map(\.id)
        let layout = DockLayout.make(placement: placement, count: store.bots.count, screen: surroundings.screen, notch: surroundings.notch, labelWidth: Self.width(of: store.summary), spot: spots[placement] ?? 0.5, dialog: size)
        stage = Stage(layout: layout, reduced: reduced, shown: shown)
        store.changed = { [weak self] in self?.sync() }
    }

    static func width(of label: String) -> Double {
        guard !label.isEmpty else { return 0 }
        return ceil((label as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium)]).width) + 2
    }

    func botID(at slot: Int) -> String? { ids.indices.contains(slot) ? ids[slot] : nil }

    func setReduced(_ on: Bool) { stage.reduced = on }

    private func layout(at spot: Double) -> DockLayout {
        DockLayout.make(placement: placement, count: ids.count, screen: surroundings.screen, notch: surroundings.notch, labelWidth: Self.width(of: store.summary), spot: spot, dialog: size, windowFor: roomy)
    }

    var isLarge: Bool { size != nil }

    func toggleSize() {
        let before = stage.layout.dialogSize
        size = size == nil ? usual : nil
        resized(from: before)
    }

    private func resized(from before: CGSize) {
        roomy = CGSize(width: max(before.width, roomy?.width ?? 0), height: max(before.height, roomy?.height ?? 0))
        intent.pin()
        sync()
        onSize(size, usual)
        onMotion()
    }

    private func edges(u: Double, depth: Double) -> Edges? {
        let f = stage.frame
        guard stage.open != nil, sheet == nil, stage.openness > 0.98, drag == nil, f.out > 0.99 else { return nil }
        let reach = Size.edgeReach
        let (low, high, far) = (u - f.boxLow, f.boxHigh - u, f.boxDepth - depth)
        guard min(low, high, far) > -reach, depth > f.trayDepth + 26 else { return nil }
        for (side, isLow) in [(low, true), (high, false)] where hypot(side - 9, far - 9) < 9 { return Edges(far: true, low: isLow, high: !isLow) }
        guard abs(low) < reach || abs(high) < reach || abs(far) < reach else { return nil }
        if abs(far) < reach { return min(low, high) > 26 ? Edges(far: true) : nil }
        return far > 26 ? Edges(low: abs(low) < reach, high: abs(high) < reach) : nil
    }

    func grasp(_ edges: Edges) {
        guard stage.open != nil, drag == nil, pulling == nil else { return }
        pulling = edges
        edge = edges
        intent.pin()
        onWake(nil)
    }

    func pull(to point: CGPoint) {
        guard let pulling, let slot = stage.open else { return }
        let screen = surroundings.screen
        let layout = stage.layout
        let before = CGSize(width: layout.wide, height: stage.tall.target)
        var next = before
        let u = layout.along(of: point, on: screen)
        let depth = switch placement {
        case .left: point.x
        case .right: screen.width - point.x
        case .top: point.y
        }
        if pulling.far {
            if layout.isTop { next.height = depth - layout.trayDepth } else { next.width = depth - layout.trayDepth }
        }
        if pulling.low || pulling.high {
            var (short, long) = (0.0, layout.along)
            for _ in 0..<30 {
                let middle = (short + long) / 2
                let center = layout.dialogCenter(slot: slot, length: middle)
                if pulling.high ? center + middle / 2 < u : center - middle / 2 > u { short = middle } else { long = middle }
            }
            if layout.isTop { next.width = short } else { next.height = short }
        }
        size = next
        let fitted = self.layout(at: spots[placement] ?? 0.5).dialogSize
        guard fitted != before || !layout.chosen else { return }
        size = fitted
        sync()
        onMotion()
    }

    func letGo() {
        guard pulling != nil else { return }
        pulling = nil
        edge = nil
        if let size { usual = size }
        onSize(size, usual)
    }

    func grab(at point: CGPoint) {
        guard drag == nil, stage.visible else { return }
        close()
        let layout = stage.layout
        drag = Drag(point: point, lead: layout.along(of: point, on: surroundings.screen) - stage.frame.trayHigh)
        stage.hover(nil)
        stage.grasp(true)
        onWake(nil)
        onMotion()
    }

    func drag(to point: CGPoint) {
        guard let start = drag, start.point != point else { return }
        let screen = surroundings.screen
        if !start.moved {
            guard hypot(point.x - start.point.x, point.y - start.point.y) >= Tuning.dragStart else { return }
            drag?.moved = true
        }
        let held = CGPoint(x: clamp(point.x, 0, screen.width), y: clamp(point.y, 0, screen.height))
        drag?.point = held
        placement = DockLayout.nearest(to: held, on: screen, from: placement)
        let plain = layout(at: 0)
        let half = (plain.trayHigh - plain.trayLow) / 2
        let middle = plain.along(of: held, on: screen) - (drag?.lead ?? 0) - half
        spots[placement] = layout(at: middle / plain.along).spot
        sync()
        onMotion()
    }

    func drop() {
        guard let last = drag else { return }
        drag = nil
        stage.grasp(false)
        if last.moved {
            let along = stage.layout.along
            if let spot = spots[placement], abs(spot - 0.5) * along < Tuning.magnet { spots[placement] = 0.5 }
            sync(settling: true)
            onPlace(placement, spots)
        }
        onMotion()
    }

    func sync(settling: Bool = false) {
        let next = store.bots.map(\.id)
        if next != ids {
            let old = ids
            let place = { (slot: Int) in old.indices.contains(slot) ? next.firstIndex(of: old[slot]) : slot < max(1, next.count) ? slot : nil }
            let target = intent.open.flatMap(place)
            stage.remap(count: max(1, next.count), place)
            intent.remap { _ in target }
            ids = next
        }
        let layout = layout(at: spots[placement] ?? 0.5)
        if layout != stage.layout || stage.moving {
            stage.relayout(layout, spec: settling ? Tuning.drop : Tuning.tray, held: drag != nil, pulled: pulling != nil)
            onMotion()
        }
        if intent.open == nil, stage.open != nil {
            stage.hide()
            onMotion()
        }
        fit()
        store.opened(intent.open.flatMap(botID))
    }

    func place(_ next: Placement) {
        guard next != placement else { return }
        close()
        drop()
        placement = next
        onPlace(next, spots)
        sync()
    }

    func surround(_ next: Surroundings) {
        guard next != surroundings else { return }
        surroundings = next
        sync()
    }

    func setVisible(_ on: Bool) {
        if !on { close(); drop() }
        stage.setVisible(on)
        onMotion()
    }

    func zone(u: Double, v: Double) -> Zone {
        let f = stage.frame
        let depth = v + f.sunk
        guard depth >= -1, f.out > 0.3 else { return .outside }
        if let edges = edges(u: u, depth: depth) { return .edge(edges) }
        if depth <= f.trayDepth, u >= f.trayLow, u <= f.trayHigh {
            if let slot = stage.layout.slots.firstIndex(where: { $0.reach.contains(u) }) { return .avatar(slot) }
            return .tray
        }
        if stage.open == nil, stage.openness < 0.1, stage.layout.gripDistance(u: u, v: depth, trayHigh: f.trayHigh) <= Size.gripReach { return .grip }
        if stage.open != nil || stage.openness > 0.3 {
            if DockPath(layout: stage.layout).body(f).contains(stage.layout.toWindow(u, max(0.5, v))) { return .dialog }
        }
        return .outside
    }

    func pointer(at point: CGPoint) {
        guard drag == nil, pulling == nil else { return }
        let (u, v) = stage.layout.fromWindow(point)
        let zone = zone(u: u, v: v)
        let slot: Int? = if case .avatar(let i) = zone { i } else { nil }
        zoneNow = zone
        let near: Edges? = if case .edge(let edges) = zone { edges } else { nil }
        if near != edge { edge = near }
        if slot != stage.hovered {
            stage.hover(slot)
            if let id = slot.flatMap(botID) { store.warm(id) }
            onMotion()
        }
        if (zone == .grip) != (stage.grip.target > 0.5) {
            stage.grasp(zone == .grip)
            onMotion()
        }
        intent.pointer(zone, u: u, v: v, at: clock())
        onWake(intent.wakeAt)
    }

    func wake() {
        apply(intent.tick(clock()))
        onWake(intent.wakeAt)
    }

    func click(slot: Int) {
        apply(intent.click(slot, at: clock()))
    }

    func present(_ slot: Int, sheet: Sheet? = nil) {
        apply(intent.present(slot))
        if let sheet { show(sheet) }
    }

    func close() {
        apply(intent.dismiss())
        onWake(nil)
    }

    func show(_ next: Sheet?) {
        let next = next == sheet ? nil : next
        sheet = next
        if let next {
            lastSheet = next
            intent.pin()
        }
        stage.showSheet(next != nil)
        fit()
        onMotion()
    }

    func offer(_ on: Bool) -> Bool {
        let bot = stage.open.flatMap(botID).flatMap(store.bot)
        let fits = on && bot != nil && zoneNow == .dialog
        if fits != offered { offered = fits }
        return fits && bot?.host == nil
    }

    func receive(_ load: Pasted) -> Bool {
        defer { offered = false }
        guard let id = stage.open.flatMap(botID) else { return false }
        intent.pin()
        switch load {
        case .files(let urls): return store.attach(urls, to: id)
        case .image(let data): return store.paste(data, to: id) != nil
        case .other: return false
        }
    }

    func compose(_ on: Bool) {
        if on, intent.open != nil { intent.pin() }
    }

    func measured(_ part: Part, _ height: Double, for id: String?, chat: ChatRef? = nil) {
        let id = id ?? ""
        guard heights[id]?[part] != height || part == .talk && measuredChat[id] != chat else { return }
        heights[id, default: [:]][part] = height
        if part == .talk { measuredChat[id] = chat }
        fit()
    }

    private func height(for id: String) -> Double? {
        guard let parts = heights[id], let talk = parts[.talk], measuredChat[id] == store.bot(id)?.chat else { return nil }
        return ceil(talk + parts[.header, default: 0] + parts[.ask, default: 0] + parts[.composer, default: 0]) + 1
    }

    private func hold(_ id: String) -> Double? {
        guard let height = height(for: id) else { return held?.height }
        let key = id + "/" + (measuredChat[id]?.id ?? "")
        let next = held?.key == key ? max(held?.height ?? 0, height) : height
        held = (key, min(next, stage.layout.tallest))
        return held?.height
    }

    private func fit() {
        guard let slot = stage.open else { return }
        let id = botID(at: slot) ?? ""
        let content = stage.layout.chosen ? stage.layout.tallest : hold(id) ?? stage.layout.shortest
        let list = sheet == nil ? 0 : heights[id]?[.sheet] ?? 0
        let before = stage.tall.target
        stage.fit(max(content, list))
        if stage.tall.target != before { onMotion() }
    }

    private func apply(_ move: IntentMove) {
        switch move {
        case .none:
            return
        case .open(let slot):
            if sheet != nil { show(nil) }
            if stage.open != slot { held = nil }
            stage.show(slot, tall: stage.layout.chosen ? stage.layout.tallest : hold(botID(at: slot) ?? "") ?? stage.layout.shortest)
            store.opened(botID(at: slot))
        case .close:
            letGo()
            if sheet != nil { show(nil) }
            stage.hide()
            store.opened(nil)
            onRelease()
        }
        onMotion()
    }

    func step(_ dt: Double) {
        stage.step(dt)
        if roomy != nil, pulling == nil, stage.still {
            roomy = nil
            sync()
        }
    }

    func follow(_ url: URL, from bot: Bot) -> Bool {
        guard let number = Markdown.itemNumber(url) else { return false }
        if store.showAsk(number: number, for: bot.id) { return true }
        store.peek(at: number, on: bot.host?.on)
        if sheet != .item { show(.item) }
        return true
    }
}

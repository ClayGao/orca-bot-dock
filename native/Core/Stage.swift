import Foundation

struct Stage {
    private(set) var layout: DockLayout
    private(set) var open: Int?
    private(set) var origin = 0
    private(set) var hovered: Int?
    private(set) var presence: [Spring]
    private(set) var lifts: [Spring]
    private(set) var out = Spring(0, spec: Tuning.slideOut)
    private(set) var grip = Spring(0, spec: Tuning.lift)
    private(set) var sheet = Spring(0, spec: Tuning.sheet)
    private var trayLow: Spring
    private var trayHigh: Spring
    private var center: Spring
    private var half: Spring
    private var depth: Spring
    private(set) var tall: Spring
    private var wide: Spring
    private var words = Spring(0, spec: Tuning.contentIn)
    private var fade = 1.0
    private var pending: DockLayout?
    var reduced = false

    init(layout: DockLayout, reduced: Bool = false, shown: Bool = true) {
        self.layout = layout
        self.reduced = reduced
        trayLow = Spring(layout.trayLow, spec: Tuning.tray)
        trayHigh = Spring(layout.trayHigh, spec: Tuning.tray)
        center = Spring(layout.slots[0].center, spec: Tuning.travel)
        half = Spring(layout.restHalf, spec: Tuning.lengthOpen)
        depth = Spring(0, spec: Tuning.depthOpen)
        tall = Spring(layout.shortest, spec: Tuning.resize)
        wide = Spring(layout.wide, spec: Tuning.resize)
        presence = layout.slots.map { _ in Spring(0, spec: Tuning.swap) }
        lifts = layout.slots.map { _ in Spring(0, spec: Tuning.lift) }
        depth.snap(restDepth)
        if shown { out.snap(1) }
    }

    private var restDepth: Double { layout.trayDepth - 3 }

    var openness: Double {
        let span = layout.isTop ? tall.value : wide.value
        return span > 0 ? (depth.value - layout.trayDepth) / span : 0
    }

    private var spread: Double {
        let span = ((layout.isTop ? wide.value : tall.value) / 2 - layout.restHalf)
        return span > 0 ? (half.value - layout.restHalf) / span : 0
    }

    var frame: DockFrame {
        DockFrame(
            trayLow: trayLow.value,
            trayHigh: trayHigh.value,
            trayDepth: layout.trayDepth,
            trayRadius: layout.trayRadius,
            fillet: layout.fillet,
            boxCenter: center.value,
            boxHalf: max(0, half.value),
            boxDepth: depth.value,
            out: out.value,
            fade: reduced ? fade : 1,
            openness: openness,
            spread: spread,
            tall: tall.value,
            words: words.value
        )
    }

    var moving: Bool { pending != nil }

    var visible: Bool { out.target > 0.5 }

    func opacity(of slot: Int) -> Double {
        guard presence.indices.contains(slot) else { return 0 }
        return smoothstep(0.42, 1, presence[slot].value)
    }

    func keeps(_ slot: Int) -> Bool {
        slot == open || slot == hovered || slot == origin || presence.indices.contains(slot) && presence[slot].value > 0.001
    }

    var speeds: [Double] { [center.velocity, half.velocity, depth.velocity] }

    private var length: Double { layout.isTop ? layout.dialogLength : tall.target }
    private var deep: Double { layout.isTop ? layout.trayDepth + tall.target : layout.dialogDepth }

    mutating func fit(_ height: Double) {
        let next = clamp(height, layout.shortest, layout.tallest)
        guard open != nil, abs(next - tall.target) > 0.25 else { return }
        let bottom = center.target + half.target
        tall.aim(next, spec: Tuning.resize)
        if layout.isTop {
            depth.aim(deep, spec: Tuning.resize)
        } else {
            let middle = openness < 0.5 ? layout.dialogCenter(slot: open!, length: length) : layout.dialogCenter(near: bottom - next / 2, length: length)
            center.aim(middle, spec: Tuning.resize)
            half.aim(next / 2, spec: Tuning.resize)
        }
        if reduced { for spring in [\Stage.tall, \Stage.center, \Stage.half, \Stage.depth] as [WritableKeyPath<Stage, Spring>] { self[keyPath: spring].snap(self[keyPath: spring].target) } }
    }

    mutating func show(_ slot: Int, tall height: Double? = nil) {
        guard layout.slots.indices.contains(slot), out.target > 0.5, pending == nil, open != slot else { return }
        let wasOpen = open != nil
        let hidden = openness < 0.02
        open = slot
        if hidden, !wasOpen {
            origin = slot
            center.snap(layout.slots[slot].center)
            half.snap(layout.restHalf)
            for i in presence.indices { presence[i].snap(i == slot ? 1 : 0) }
        }
        let goal = clamp(height ?? tall.target, layout.shortest, layout.tallest)
        if hidden, !wasOpen { tall.snap(goal) } else { tall.aim(goal, spec: layout.isTop ? Tuning.depthOpen : Tuning.lengthOpen) }
        for i in presence.indices { presence[i].aim(i == slot ? 1 : 0) }
        center.aim(layout.dialogCenter(slot: slot, length: length), spec: Tuning.travel)
        half.aim(length / 2, spec: Tuning.lengthOpen)
        depth.aim(deep, spec: Tuning.depthOpen)
        words.aim(1, spec: Tuning.contentIn)
        if reduced {
            words.snap(1)
            tall.snap(tall.target)
            if hidden, !wasOpen { fade = 0 }
            center.snap(center.target)
            half.snap(half.target)
            depth.snap(depth.target)
        }
    }

    mutating func hide() {
        guard let slot = open else { return }
        open = nil
        origin = slot
        if reduced { return }
        words.aim(0, spec: Tuning.contentOut)
        let home = layout.slots[slot].center
        center.aim(home, spec: abs(center.value - home) < half.value / 2 ? Tuning.home : Tuning.lengthClose)
        half.aim(layout.restHalf, spec: Tuning.lengthClose)
        depth.aim(restDepth, spec: Tuning.depthClose)
    }

    mutating func hover(_ slot: Int?) {
        hovered = slot
        for i in lifts.indices { lifts[i].aim(i == slot ? 1 : 0) }
    }

    mutating func grasp(_ on: Bool) { grip.aim(on ? 1 : 0) }

    var gripSeen: Double {
        let over = depth.value > layout.trayDepth ? center.value + half.value - trayHigh.value : 0
        return (1 - smoothstep(0, 0.12, max(openness, reduced && open != nil ? 1 : 0))) * (1 - smoothstep(1, 5, over))
    }

    mutating func showSheet(_ on: Bool) {
        sheet.aim(on ? 1 : 0)
    }

    mutating func setVisible(_ on: Bool) {
        if !on { hide() }
        out.aim(on ? 1 : 0, spec: on ? Tuning.slideOut : Tuning.slideAway)
    }

    mutating func relayout(_ next: DockLayout, spec: SpringSpec = Tuning.tray, held: Bool = false, pulled: Bool = false) {
        if next.placement != layout.placement || next.notch != layout.notch {
            if out.target > 0.5 || pending != nil {
                hide()
                pending = next
                out.aim(0, spec: Tuning.slideAway)
            } else {
                adopt(next)
            }
            return
        }
        if pending != nil {
            pending = nil
            out.aim(1, spec: Tuning.slideOut)
        }
        let count = next.slots.count
        let shift = (next.along - layout.along) / 2
        layout = next
        for keep in [\Stage.trayLow, \Stage.trayHigh, \Stage.center] as [WritableKeyPath<Stage, Spring>] { self[keyPath: keep].value += shift }
        resize(&presence, count, Tuning.swap)
        resize(&lifts, count, Tuning.lift)
        trayLow.aim(next.trayLow, spec: spec)
        trayHigh.aim(next.trayHigh, spec: spec)
        if held {
            trayLow.snap(next.trayLow)
            trayHigh.snap(next.trayHigh)
        }
        if let slot = open, slot < count {
            let resized = abs(next.wide - wide.target) > 0.01 || next.chosen || pulled
            let spec = resized ? Tuning.resize : nil
            tall.aim(next.chosen ? next.tallest : clamp(tall.target, next.shortest, next.tallest), spec: spec)
            wide.aim(next.wide, spec: spec)
            center.aim(next.dialogCenter(slot: slot, length: length), spec: spec)
            half.aim(length / 2, spec: spec)
            depth.aim(deep, spec: spec)
            if pulled || reduced && resized { for spring in [\Stage.tall, \Stage.wide, \Stage.center, \Stage.half, \Stage.depth] as [WritableKeyPath<Stage, Spring>] { self[keyPath: spring].snap(self[keyPath: spring].target) } }
        } else {
            wide.snap(next.wide)
            open = nil
            words.aim(0, spec: Tuning.contentOut)
            origin = min(origin, count - 1)
            center.aim(next.slots[origin].center)
            half.aim(next.restHalf)
            depth.aim(restDepth)
        }
    }

    mutating func move(slot from: Int?, to next: Int?) {
        guard let from, let next, from != next, presence.indices.contains(next), presence.indices.contains(from) else { return }
        presence.swapAt(from, next)
        if open == from { open = next }
        if origin == from { origin = next }
    }

    private func resize(_ springs: inout [Spring], _ count: Int, _ spec: SpringSpec) {
        while springs.count > count { springs.removeLast() }
        while springs.count < count { springs.append(Spring(0, spec: spec)) }
    }

    private mutating func adopt(_ next: DockLayout) {
        let (hidden, held) = (out, grip)
        self = Stage(layout: next, reduced: reduced, shown: false)
        out = hidden
        grip = held
        pending = nil
    }

    mutating func step(_ elapsed: Double) {
        let dt = min(max(0, elapsed), Tuning.longestStep)
        trayLow.step(dt)
        trayHigh.step(dt)
        center.step(dt)
        half.step(dt)
        depth.step(dt)
        tall.step(dt)
        wide.step(dt)
        out.step(dt, scale: 0.05)
        sheet.step(dt, scale: 0.05)
        grip.step(dt, scale: 0.05)
        words.step(dt, scale: 0.05)
        for i in presence.indices { presence[i].step(dt, scale: 0.05) }
        for i in lifts.indices { lifts[i].step(dt, scale: 0.05) }
        if reduced {
            let change = dt / Tuning.reducedFade
            fade = open == nil ? max(0, fade - change) : min(1, fade + change)
            trayLow.snap(trayLow.target)
            trayHigh.snap(trayHigh.target)
            if open == nil, fade == 0 {
                depth.snap(restDepth)
                half.snap(layout.restHalf)
                center.snap(layout.slots[origin].center)
            }
        }
        if let next = pending, out.value < 0.03 {
            adopt(next)
            out.aim(1, spec: Tuning.slideOut)
        }
    }

    var still: Bool {
        guard pending == nil, [trayLow, trayHigh, center, half, depth, tall, wide].allSatisfy({ $0.settled() }) else { return false }
        guard out.settled(scale: 0.05), sheet.settled(scale: 0.05), grip.settled(scale: 0.05), words.settled(scale: 0.05) else { return false }
        guard (presence + lifts).allSatisfy({ $0.settled(scale: 0.05) }) else { return false }
        return !reduced || (open == nil ? openness <= 0 : fade == 1)
    }
}

import CoreGraphics
import Foundation

let desk = CGSize(width: 1920, height: 1080)

func layout(_ place: Placement, _ count: Int = 3, notch: Notch? = nil, label: Double = 50) -> DockLayout {
    DockLayout.make(placement: place, count: count, screen: desk, notch: notch, labelWidth: label)
}

func run(_ stage: inout Stage, _ seconds: Double, dt: Double = 1 / 120) {
    var left = seconds
    while left > 1e-9 { stage.step(min(dt, left)); left -= dt }
}

@MainActor
func motionTests() async {
    await Check.test("a spring ends at its target whatever the frame rate") {
        var ends: [Double] = []
        for rate in [30.0, 60, 120, 240] {
            var spring = Spring(0, spec: SpringSpec(response: 0.4, damping: 0.8))
            spring.aim(100)
            for _ in 0..<Int(rate * 0.2) { spring.step(1 / rate) }
            ends.append(spring.value)
        }
        Check.that(ends.max()! - ends.min()! < 1e-6, "same place after 0.2 s: \(ends)")
        for damping in [0.5, 1.0] {
            var spring = Spring(0, spec: SpringSpec(response: 0.4, damping: damping))
            spring.aim(100)
            for _ in 0..<600 { spring.step(1 / 60) }
            Check.that(spring.value == 100 && spring.velocity == 0, "settles for damping \(damping)")
        }
    }

    await Check.test("turning back keeps position and speed") {
        for place in Placement.allCases {
            for wait in stride(from: 0.02, through: 0.5, by: 0.04) {
                var stage = Stage(layout: layout(place))
                stage.show(1)
                run(&stage, wait)
                let (before, speed) = (stage.frame, stage.speeds)
                stage.hide()
                Check.that(stage.frame == before && stage.speeds == speed, "\(place) nothing jumps at \(wait)")
                stage.step(1 / 240)
                Check.that(abs(stage.frame.boxDepth - before.boxDepth) <= abs(speed[2]) / 240 + 3, "\(place) goes on from its speed at \(wait)")
            }
        }
    }

    await Check.test("an interrupted opening ends closed, at the same avatar") {
        var stage = Stage(layout: layout(.right))
        stage.show(2)
        run(&stage, 0.15)
        stage.hide()
        run(&stage, 3)
        Check.that(stage.still && stage.open == nil, "still and closed")
        Check.that(stage.openness <= 0 && stage.frame.contentOpacity == 0, "nothing left over")
        Check.that(abs(stage.frame.boxCenter - stage.layout.slots[2].center) < 0.1, "back at the third avatar")
        stage.show(0)
        run(&stage, 0.1)
        stage.hide()
        run(&stage, 0.05)
        stage.show(0)
        run(&stage, 3)
        Check.that(stage.still && stage.open == 0 && stage.opacity(of: 0) == 1, "opens fully after two turns")
    }

    await Check.test("switching never closes the dialog and shows one bot at the end") {
        var stage = Stage(layout: layout(.left))
        stage.show(0)
        run(&stage, 2)
        for slot in [1, 2, 0, 2] {
            stage.show(slot)
            for _ in 0..<8 {
                stage.step(1 / 60)
                Check.that(stage.openness > 0.95, "stays open")
                Check.that((0..<3).map { stage.opacity(of: $0) }.filter { $0 > 0.5 }.count <= 1, "at most one is readable")
            }
        }
        run(&stage, 2)
        Check.that((0..<3).map { stage.opacity(of: $0) } == [0, 0, 1], "only the last one")
    }

    await Check.test("words come with the shape and leave before it") {
        var stage = Stage(layout: layout(.right))
        stage.show(1)
        var dark = 0
        for _ in 0..<120 {
            stage.step(1 / 120)
            if stage.openness > 0.12, stage.frame.contentOpacity < 0.3 { dark += 1 }
            if stage.openness > 0.35 { Check.that(stage.frame.contentOpacity > 0.8, "readable at \(stage.openness): \(stage.frame.contentOpacity)") }
        }
        Check.that(dark <= 2, "never a large empty shape, \(dark) frames")
        run(&stage, 2)
        stage.hide()
        var goneAt: Double?
        for n in 0..<120 where goneAt == nil {
            stage.step(1 / 120)
            if stage.frame.contentOpacity < 0.02 { goneAt = Double(n); Check.that(stage.openness > 0.4, "gone while the shape is still \(stage.openness)") }
        }
        Check.that(goneAt != nil, "leaves")
    }

    await Check.test("words never jump when the opening is turned around") {
        var stage = Stage(layout: layout(.right))
        var last = 0.0
        for n in 0..<240 {
            if [0, 30, 66].contains(n) { stage.show(1) }
            if [18, 48, 120].contains(n) { stage.hide() }
            stage.step(1 / 120)
            let now = stage.frame.contentOpacity
            Check.that(abs(now - last) < 0.3, "from \(last) to \(now) at \(n)")
            last = now
        }
    }

    await Check.test("with reduced motion the shape does not travel") {
        var stage = Stage(layout: layout(.right), reduced: true)
        stage.show(1)
        let depth = stage.frame.boxDepth
        Check.that(depth == stage.layout.dialogDepth && stage.frame.contentOpacity == 0, "full size, not visible yet")
        run(&stage, 0.05)
        Check.that(stage.frame.boxDepth == depth && stage.frame.fade > 0 && stage.frame.fade < 1, "only fades")
        stage.hide()
        run(&stage, 1)
        Check.that(stage.still && stage.frame.fade == 0 && stage.openness <= 0, "fades out, then rests")
    }

    await Check.test("moving to another edge leaves first, then arrives") {
        var stage = Stage(layout: layout(.right))
        stage.show(0)
        run(&stage, 1)
        stage.relayout(layout(.top))
        Check.that(stage.layout.placement == .right, "not at once")
        run(&stage, 3)
        Check.that(stage.layout.placement == .top && stage.still && stage.frame.out == 1, "arrived")
        stage.relayout(layout(.left))
        run(&stage, 0.05)
        stage.relayout(layout(.top))
        run(&stage, 2)
        Check.that(stage.layout.placement == .top && stage.frame.out == 1, "changing your mind works")
    }

    await Check.test("bots can come and go while the dialog is open") {
        var stage = Stage(layout: layout(.right, 2))
        stage.show(1)
        run(&stage, 1)
        stage.relayout(layout(.right, 8))
        run(&stage, 2)
        Check.that(stage.open == 1 && stage.still, "still open")
        stage.relayout(layout(.right, 1))
        run(&stage, 2)
        Check.that(stage.open == nil && stage.openness <= 0, "closes when its bot is gone")
    }

    await Check.test("everything fits its window") {
        for place in Placement.allCases {
            for count in [1, 3, 8, 20] {
                for notch in place == .top ? [nil, Notch(width: 185, height: 32)] : [nil] {
                    let one = DockLayout.make(placement: place, count: count, screen: notch == nil ? desk : CGSize(width: 1512, height: 982), notch: notch, labelWidth: 60)
                    Check.that(one.trayLow >= 0 && one.trayHigh <= one.along, "\(place) \(count) tray")
                    Check.that(one.slots.count == count && zip(one.slots, one.slots.dropFirst()).allSatisfy { $1.center - $0.center >= one.avatar }, "\(place) \(count) no overlap")
                    for i in 0..<count {
                        let c = one.dialogCenter(slot: i)
                        Check.that(c - one.dialogLength / 2 >= 0 && c + one.dialogLength / 2 <= one.along, "\(place) \(count) dialog")
                    }
                    if let notch { Check.that(one.slots.allSatisfy { abs($0.center - one.along / 2) > notch.width / 2 + one.avatar / 2 - 0.1 }, "nothing under the notch") }
                }
            }
        }
    }

    await Check.test("the shape is one piece that touches the edge, mirrored on the other side") {
        var stage = Stage(layout: layout(.right))
        stage.show(0)
        for _ in 0..<60 {
            stage.step(1 / 60)
            let f = stage.frame
            let right = DockPath(layout: stage.layout).body(f)
            let left = DockPath(layout: layout(.left)).body(f)
            Check.that(right.componentsSeparated().count == 1, "one piece at \(f.openness)")
            Check.that(abs(right.boundingBoxOfPath.maxX - stage.layout.window.width) < 0.5, "touches the edge")
            Check.that(abs(right.boundingBoxOfPath.width - left.boundingBoxOfPath.width) < 0.01, "mirrored")
        }
    }

    await Check.test("a quick sweep opens nothing, resting opens") {
        var intent = Intent()
        var now = 0.0
        for step in 0..<12 {
            now += 0.01
            intent.pointer(.avatar(step / 4), u: Double(step) * 14, v: 20, at: now)
            Check.that(intent.tick(now) == .none, "sweep")
        }
        intent.pointer(.outside, u: 300, v: 20, at: now + 0.01)
        Check.that(intent.tick(now + 2) == .none && intent.wakeAt == nil, "nothing later")
        intent.pointer(.avatar(1), u: 60, v: 20, at: 10)
        Check.that(intent.tick(10.05) == .none, "not yet")
        Check.that(intent.tick(10 + Tuning.openDelay) == .open(1), "opens after the delay")
    }

    await Check.test("the way from the avatar to the dialog does not close or switch") {
        var intent = Intent()
        intent.pointer(.avatar(0), u: 50, v: 20, at: 0)
        _ = intent.tick(1)
        for (n, zone) in [Zone.avatar(1), .avatar(1), .tray, .dialog].enumerated() {
            let now = 2 + Double(n) * 0.05
            intent.pointer(zone, u: 60 + Double(n), v: 25 + Double(n) * 12, at: now)
            Check.that(intent.tick(now) == .none, "step \(n)")
        }
        Check.that(intent.open == 0 && intent.wakeAt == nil, "still the first bot")
        intent.pointer(.outside, u: 0, v: 600, at: 3)
        intent.pointer(.dialog, u: 0, v: 300, at: 3.1)
        Check.that(intent.tick(4) == .none && intent.open == 0, "coming back in time keeps it open")
        intent.pointer(.outside, u: 0, v: 600, at: 5)
        Check.that(intent.tick(5 + Tuning.leaveDelay) == .close, "leaving closes")
    }

    await Check.test("a pinned dialog stays, and closing it does not reopen under the pointer") {
        var intent = Intent()
        intent.pointer(.avatar(0), u: 50, v: 20, at: 0)
        Check.that(intent.click(0, at: 0.02) == .open(0), "click opens at once")
        intent.pointer(.outside, u: 0, v: 900, at: 1)
        Check.that(intent.tick(9) == .none, "stays")
        intent.pointer(.avatar(1), u: 100, v: 20, at: 10)
        Check.that(intent.tick(11) == .none, "hovering another avatar changes nothing")
        Check.that(intent.click(1, at: 11) == .open(1), "a click switches")
        Check.that(intent.click(1, at: 12) == .close, "a second click closes")
        intent.pointer(.avatar(1), u: 101, v: 20, at: 12.1)
        Check.that(intent.tick(14) == .none && intent.open == nil, "does not reopen in place")
        intent.pointer(.outside, u: 101, v: 300, at: 15)
        intent.pointer(.avatar(1), u: 101, v: 20, at: 16)
        Check.that(intent.tick(17) == .open(1), "opens again after leaving")
    }

    await Check.test("frame counting") {
        var count = FrameCount(period: 1.0 / 60)
        for n in [0, 1, 2, 4, 5, 9] { count.frame(at: Double(n) / 60) }
        Check.that(count.shown == 5 && count.dropped == 4, "\(count.shown) \(count.dropped)")
        count.begin()
        count.frame(at: 5)
        Check.that(count.dropped == 4, "a pause is not a dropped frame")
    }
}

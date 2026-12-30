import AppKit

@MainActor
func shapeTests() async {
    let words = Words(chinese: false)

    @Sendable func radii(_ path: CGPath) -> (worst: Double, at: CGPoint) {
        var corners: [CGPoint] = []
        path.applyWithBlock { element in if element.pointee.type != .closeSubpath { corners.append(element.pointee.points[0]) } }
        var dense: [CGPoint] = []
        for i in corners.indices.dropFirst() {
            let (a, b) = (corners[i - 1], corners[i])
            let size = hypot(b.x - a.x, b.y - a.y)
            let parts = max(1, Int(size / 0.25))
            for k in 0..<parts { dense.append(CGPoint(x: a.x + (b.x - a.x) * Double(k) / Double(parts), y: a.y + (b.y - a.y) * Double(k) / Double(parts))) }
        }
        var steps: [CGPoint] = []
        for p in dense { if steps.last.map({ hypot(p.x - $0.x, p.y - $0.y) >= 0.9 }) ?? true { steps.append(p) } }
        var area = 0.0
        for i in steps.indices { let (a, b) = (steps[i], steps[(i + 1) % steps.count]); area += a.x * b.y - b.x * a.y }
        var worst = (Double.infinity, CGPoint.zero)
        guard steps.count > 5 else { return worst }
        for i in 2..<steps.count - 2 {
            let (a, b, c) = (steps[i - 2], steps[i], steps[i + 2])
            let cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
            guard cross * area < 0, abs(cross) > 1e-6 else { continue }
            let radius = hypot(b.x - a.x, b.y - a.y) * hypot(c.x - b.x, c.y - b.y) * hypot(c.x - a.x, c.y - a.y) / (2 * abs(cross))
            if radius < worst.0 { worst = (radius, b) }
        }
        return worst
    }

    await Check.test("no frame has a sharp inner corner") {
        let notched = Notch(width: 185, height: 32)
        var (frames, tightest) = (0, Double.infinity)
        for (place, notch) in [(Placement.right, nil), (.left, nil), (.top, nil), (.top, notched)] as [(Placement, Notch?)] {
            for count in [1, 2, 3, 8] {
                for spot in [0.5, 0.0, 1.0] {
                    let dock = Dock(store: Fixtures.store(words, bots: count), placement: place, spots: [place: spot], surroundings: Surroundings(screen: notch == nil ? desk : CGSize(width: 1512, height: 982), notch: notch))
                    @MainActor func watch(_ seconds: Double, _ what: String) {
                        for _ in 0..<Int(seconds * 60) {
                            dock.step(1 / 60)
                            let f = dock.stage.frame
                            guard f.boxDepth - f.trayDepth > 2 else { continue }
                            let path = DockPath(layout: dock.stage.layout).body(f)
                            let (radius, at) = radii(path)
                            frames += 1
                            tightest = min(tightest, radius)
                            Check.that(radius >= 5, "\(place) notch \(notch != nil) \(count) bots at \(spot), \(what): \(radius) at \(at), rise \(f.boxDepth - f.trayDepth)")
                        }
                    }
                    @MainActor func say(_ slot: Int, _ talk: Double) { dock.measured(.talk, talk, for: dock.store.bots[slot].id, chat: dock.store.bots[slot].chat) }
                    for slot in Set([0, count / 2, count - 1]) {
                        say(slot, 420)
                        dock.present(slot); watch(0.8, "open")
                        dock.close(); watch(0.6, "close")
                        say(slot, 100)
                        dock.present(slot); watch(0.5, "open short")
                        say(slot, 900); watch(0.15, "grow")
                        dock.close(); watch(0.6, "close after growing")
                    }
                    for slot in 0..<count { say(slot, slot % 2 == 0 ? 900 : 100) }
                    for wait in [0.06, 0.12, 0.2] {
                        dock.present(count / 2); watch(wait, "interrupted opening")
                        dock.close(); watch(wait, "interrupted closing")
                    }
                    if spot == 0.5 {
                        dock.present(count - 1); watch(0.3, "open")
                        dock.toggleSize(); watch(0.5, "larger")
                        dock.toggleSize(); watch(0.15, "smaller")
                        dock.close(); watch(0.5, "close while shrinking")
                    }
                    dock.present(0); watch(0.2, "open")
                    dock.present(count - 1); watch(0.2, "switch")
                    dock.present(0); watch(0.5, "switch back")
                    dock.close(); watch(0.6, "close")
                }
            }
        }
        Check.that(frames > 5000, "\(frames) frames")
        print("     \(frames) frames, tightest inner corner \(String(format: "%.1f", tightest)) pt")
    }

    await Check.test("a dialog that grew upward still closes evenly around its bot") {
        for place in [Placement.right, .left] {
            let store = Fixtures.store(words, bots: 1)
            let dock = Dock(store: store, placement: place, surroundings: Surroundings(screen: desk))
            dock.measured(.talk, 100, for: store.bots[0].id, chat: store.bots[0].chat)
            dock.present(0); dock.finish()
            dock.measured(.talk, 540, for: store.bots[0].id, chat: store.bots[0].chat)
            dock.finish()
            let middle = dock.stage.layout.slots[0].center
            Check.that(abs(dock.stage.frame.boxCenter - middle) > 50, "grew to one side")
            dock.close()
            while !dock.stage.still {
                dock.step(1 / 120)
                let f = dock.stage.frame
                if f.boxDepth > f.trayDepth + 2 { Check.that(min(f.trayLow - f.boxLow, f.boxHigh - f.trayHigh) > -0.75, "\(place) no shoulders: \(f.trayLow - f.boxLow), \(f.boxHigh - f.trayHigh)") }
                if f.boxHalf < (f.trayHigh - f.trayLow) / 2 + 2, f.boxDepth > f.trayDepth { Check.that(abs(f.boxCenter - middle) < 0.6, "\(place) \(f.boxCenter - middle)") }
                Check.that(f.boxHigh <= dock.stage.layout.along && f.boxLow >= 0, "stays in the window")
            }
        }
    }

    await Check.test("both sides of one bot's bump are the same, and it moves without jumps") {
        for place in Placement.allCases {
            let dock = Dock(store: Fixtures.store(words, bots: 1), placement: place, surroundings: Surroundings(screen: desk))
            let middle = dock.stage.layout.slots[0].center
            dock.present(0)
            var last: CGPath?
            for n in 0..<100 {
                if n == 30 { dock.close() }
                dock.step(1 / 240)
                let f = dock.stage.frame
                let layout = dock.stage.layout
                let path = DockPath(layout: layout).body(f)
                guard f.boxDepth > f.trayDepth + 0.01 else { continue }
                if place != .top {
                    for u in stride(from: 1.0, to: 60, by: 3) {
                        for v in stride(from: 1.0, to: 200, by: 7) {
                            Check.that(path.contains(layout.toWindow(middle - u, v)) == path.contains(layout.toWindow(middle + u, v)), "\(place) mirrored at \(u), \(v)")
                        }
                    }
                }
                if let last {
                    let (a, b) = (last.boundingBoxOfPath, path.boundingBoxOfPath)
                    Check.that(abs(a.width - b.width) < 24 && abs(a.height - b.height) < 24, "\(place) grows step by step")
                }
                last = path
            }
        }
    }
}

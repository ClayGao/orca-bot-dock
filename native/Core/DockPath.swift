import CoreGraphics
import Foundation

struct DockFrame: Equatable {
    var trayLow = 0.0
    var trayHigh = 0.0
    var trayDepth = 0.0
    var trayRadius = 0.0
    var fillet = 0.0
    var boxCenter = 0.0
    var boxHalf = 0.0
    var boxDepth = 0.0
    var out = 1.0
    var fade = 1.0
    var openness = 0.0
    var spread = 0.0
    var tall = 0.0
    var words = 1.0

    var boxLow: Double { boxCenter - boxHalf }
    var boxHigh: Double { boxCenter + boxHalf }
    var sunk: Double { (1 - out) * (trayDepth + 6) }

    var contentOpacity: Double {
        smoothstep(Tuning.contentStart, Tuning.contentEnd, min(openness, spread)) * clamp(words, 0, 1) * fade
    }
}

private enum Corner {
    static let reach = 1.52866483
    static let points: [(Double, Double)] = [
        (1.08849323, 0), (0.86840689, 0), (0.63149399, 0.07491100),
        (0.37282392, 0.16905899), (0.16906013, 0.37282401), (0.07491100, 0.63149399),
        (0, 0.86840701), (0, 1.08849299), (0, 1.52866483)
    ]
}

struct DockPath {
    let layout: DockLayout

    private func point(_ u: Double, _ v: Double, _ sunk: Double) -> CGPoint {
        layout.toWindow(u, v - sunk)
    }

    private func turn(_ path: CGMutablePath, at c: (Double, Double), from a: (Double, Double), to b: (Double, Double), radius: Double, sunk: Double) {
        if radius < 0.01 {
            path.addLine(to: point(c.0, c.1, sunk))
            return
        }
        let at = { (s: Double, t: Double) in
            point(c.0 - a.0 * s * radius + b.0 * t * radius, c.1 - a.1 * s * radius + b.1 * t * radius, sunk)
        }
        path.addLine(to: at(Corner.reach, 0))
        for i in stride(from: 0, to: 9, by: 3) {
            let p = Corner.points
            path.addCurve(to: at(p[i + 2].0, p[i + 2].1), control1: at(p[i].0, p[i].1), control2: at(p[i + 1].0, p[i + 1].1))
        }
    }

    private func hump(low: Double, high: Double, depth: Double, radius: Double, filletLow: Double, filletHigh: Double, sunk: Double) -> CGPath {
        let path = CGMutablePath()
        let width = high - low
        guard width > 0.5, depth > 0.5 else { return path }
        let r = min(radius, width / 2 / Corner.reach, depth * 0.62 / Corner.reach)
        let left = depth - r * Corner.reach
        let fl = min(filletLow, left / Corner.reach)
        let fh = min(filletHigh, left / Corner.reach)
        path.move(to: point(low - fl * Corner.reach, 0, sunk))
        turn(path, at: (low, 0), from: (1, 0), to: (0, 1), radius: fl, sunk: sunk)
        turn(path, at: (low, depth), from: (0, 1), to: (1, 0), radius: r, sunk: sunk)
        turn(path, at: (high, depth), from: (1, 0), to: (0, -1), radius: r, sunk: sunk)
        turn(path, at: (high, 0), from: (0, -1), to: (1, 0), radius: fh, sunk: sunk)
        path.closeSubpath()
        return path
    }

    func tray(_ f: DockFrame) -> CGPath {
        hump(low: f.trayLow, high: f.trayHigh, depth: f.trayDepth, radius: f.trayRadius, filletLow: f.fillet, filletHigh: f.fillet, sunk: f.sunk)
    }

    func grip(_ f: DockFrame) -> CGPath {
        let path = CGMutablePath()
        let r = layout.gripRadius
        for step in 0...24 {
            let angle = (0.04 + 0.92 * Double(step) / 24) * Double.pi / 2
            let at = point(f.trayHigh + Size.gripGap + r - r * cos(angle), Size.gripGap + r - r * sin(angle), f.sunk)
            if step == 0 { path.move(to: at) } else { path.addLine(to: at) }
        }
        return path
    }

    private func corner(_ f: DockFrame, half: Double, depth: Double, radius: Double) -> Double {
        min(radius, half / Corner.reach, depth * 0.62 / Corner.reach)
    }

    private func side(_ f: DockFrame, _ sign: Double) -> [Knot] {
        let grown = smoothstep(0, 0.5, f.openness)
        let full = f.fillet + 5 * grown
        let trayHalf = (f.trayHigh - f.trayLow) / 2
        let trayRadius = corner(f, half: trayHalf, depth: f.trayDepth, radius: f.trayRadius)
        let shared = min(full, max(0, f.trayDepth / Corner.reach - trayRadius))
        let boxRadius = corner(f, half: f.boxHalf, depth: f.boxDepth, radius: f.trayRadius + (Size.dialogRadius - f.trayRadius) * grown)
        let trayMiddle = sign * (f.trayLow + f.trayHigh) / 2
        let boxMiddle = sign * f.boxCenter
        let trayEdge = trayMiddle + trayHalf
        let boxEdge = boxMiddle + f.boxHalf
        let wide = shared + (min(full, f.boxDepth / Corner.reach - boxRadius) - shared) * smoothstep(0, 24, boxEdge - trayEdge)
        let box = Outline(from: boxMiddle, edge: boxEdge, depth: f.boxDepth, radius: boxRadius, fillet: wide)
        if boxEdge >= trayEdge { return box.knots }
        let tray = Outline(from: min(boxMiddle, trayMiddle), edge: trayEdge, depth: f.trayDepth, radius: trayRadius, fillet: shared)
        return box.joined(to: tray, radius: Size.jointRadius)
    }

    func body(_ f: DockFrame) -> CGPath {
        guard f.boxDepth > f.trayDepth + 0.01, f.boxHalf > 0.5 else { return tray(f) }
        let path = CGMutablePath()
        let low = side(f, -1).reversed().map { point(-$0.x, $0.v, f.sunk) }
        let high = side(f, 1).map { point($0.x, $0.v, f.sunk) }
        path.addLines(between: low + high)
        path.closeSubpath()
        return path
    }
}

private struct Knot {
    var x: Double
    var v: Double
    var nx: Double
    var nv: Double

    func mixed(_ b: Knot, _ t: Double) -> Knot {
        let (x, v) = (nx + (b.nx - nx) * t, nv + (b.nv - nv) * t)
        let size = max(1e-9, (x * x + v * v).squareRoot())
        return Knot(x: self.x + (b.x - self.x) * t, v: self.v + (b.v - self.v) * t, nx: x / size, nv: v / size)
    }
}

private struct Outline {
    private(set) var knots: [Knot]

    private static let quarter: [(s: Double, t: Double, ns: Double, nt: Double)] = {
        var found: [(Double, Double, Double, Double)] = [(Corner.reach, 0, 0, 1)]
        var a = (Corner.reach, 0.0)
        for i in stride(from: 0, to: 9, by: 3) {
            let (b, c, d) = (Corner.points[i], Corner.points[i + 1], Corner.points[i + 2])
            for step in 1...12 {
                let t = Double(step) / 12
                let k = 1 - t
                let mix = { (a: Double, b: Double, c: Double, d: Double) in k * k * k * a + 3 * k * k * t * b + 3 * k * t * t * c + t * t * t * d }
                let slope = { (a: Double, b: Double, c: Double, d: Double) in k * k * (b - a) + 2 * k * t * (c - b) + t * t * (d - c) }
                let ds = -slope(a.0, b.0, c.0, d.0)
                let dt = slope(a.1, b.1, c.1, d.1)
                let size = max(1e-9, (ds * ds + dt * dt).squareRoot())
                found.append((mix(a.0, b.0, c.0, d.0), mix(a.1, b.1, c.1, d.1), dt / size, ds / size))
            }
            a = d
        }
        return found
    }()

    init(from start: Double, edge: Double, depth: Double, radius: Double, fillet: Double) {
        knots = [Knot(x: min(start, edge - radius * Corner.reach), v: depth, nx: 0, nv: 1)]
        for q in Self.quarter { knots.append(Knot(x: edge - q.s * radius, v: depth - q.t * radius, nx: q.ns, nv: q.nt)) }
        for q in Self.quarter { knots.append(Knot(x: edge + q.t * fillet, v: q.s * fillet, nx: q.nt, nv: q.ns)) }
    }

    private func nearest(_ x: Double, _ v: Double) -> (distance: Double, at: Int, part: Double) {
        var best = (distance: Double.infinity, at: 0, part: 0.0)
        var side = 1.0
        for i in 0..<knots.count - 1 {
            let (a, b) = (knots[i], knots[i + 1])
            let (dx, dv) = (b.x - a.x, b.v - a.v)
            let size = dx * dx + dv * dv
            guard size > 1e-12 else { continue }
            let t = min(1, max(0, ((x - a.x) * dx + (v - a.v) * dv) / size))
            let (ox, ov) = (x - a.x - dx * t, v - a.v - dv * t)
            let far = (ox * ox + ov * ov).squareRoot()
            if far < best.distance {
                best = (far, i, t)
                side = ox * -dv + ov * dx < 0 ? -1 : 1
            }
        }
        best.distance *= side
        return best
    }

    func joined(to tray: Outline, radius: Double) -> [Knot] {
        let room = { (k: Knot) in tray.nearest(k.x + k.nx * radius, k.v + k.nv * radius).distance - radius }
        guard let end = knots.indices.dropFirst().first(where: { room(knots[$0]) <= 0 }) else { return knots }
        var (low, high) = (0.0, 1.0)
        for _ in 0..<24 {
            let middle = (low + high) / 2
            if room(knots[end - 1].mixed(knots[end], middle)) > 0 { low = middle } else { high = middle }
        }
        let leave = knots[end - 1].mixed(knots[end], low)
        let centre = (x: leave.x + leave.nx * radius, v: leave.v + leave.nv * radius)
        let touch = tray.nearest(centre.x, centre.v)
        let land = tray.knots[touch.at].mixed(tray.knots[touch.at + 1], touch.part)
        let from = atan2(leave.v - centre.v, leave.x - centre.x)
        var turn = atan2(land.v - centre.v, land.x - centre.x) - from
        while turn > Double.pi { turn -= 2 * Double.pi }
        while turn < -Double.pi { turn += 2 * Double.pi }
        let steps = max(2, Int((abs(turn) / 0.06).rounded(.up)))
        let arc = (1..<steps).map { step in
            let angle = from + turn * Double(step) / Double(steps)
            return Knot(x: centre.x + radius * cos(angle), v: centre.v + radius * sin(angle), nx: -cos(angle), nv: -sin(angle))
        }
        return Array(knots[..<end]) + [leave] + arc + [land] + Array(tray.knots[(touch.at + 1)...])
    }
}

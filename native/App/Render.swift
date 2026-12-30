import AppKit
import SwiftUI

@MainActor
final class Camera {
    private let window: NSWindow
    private let host: NSHostingView<AnyView>
    private let size: CGSize
    private let scale: Double

    init(size: CGSize, scale: Double, view: some View) {
        self.size = size
        self.scale = scale
        window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: true)
        window.appearance = NSAppearance(named: .darkAqua)
        host = NSHostingView(rootView: AnyView(view))
        host.frame = CGRect(origin: .zero, size: size)
        window.contentView = host
        settle(4)
    }

    func settle(_ turns: Int = 1) {
        for _ in 0..<turns {
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.004))
        }
    }

    func lay() {
        host.needsLayout = true
        host.layoutSubtreeIfNeeded()
        CATransaction.flush()
    }

    func shoot(crop: CGRect? = nil) -> NSBitmapImageRep {
        precondition(!window.isVisible)
        let area = crop ?? CGRect(origin: .zero, size: size)
        let wide = Int((area.width * scale / 2).rounded()) * 2
        let high = Int((area.height * scale / 2).rounded()) * 2
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = area.size
        host.layoutSubtreeIfNeeded()
        host.cacheDisplay(in: area, to: rep)
        return rep
    }

    static func write(_ rep: NSBitmapImageRep, to path: String) -> Bool {
        guard let data = rep.representation(using: .png, properties: [:]) else { return false }
        return (try? data.write(to: URL(fileURLWithPath: path))) != nil
    }
}

struct FilmStep {
    var at: Double
    var act: @MainActor (Dock) -> Void
}

@MainActor
struct Film {
    var name: String
    var length: Double
    var steps: [FilmStep]
    var route: [CGPoint] = []

    func pull(_ t: Double, on screen: CGSize) -> CGPoint? {
        let at = (t - 0.2) / 0.55
        guard at >= 0, !route.isEmpty else { return nil }
        let leg = min(Int(at), route.count - 2)
        let part = smoothstep(0, 0.85, at - Double(leg))
        let (a, b) = (route[leg], route[leg + 1])
        return CGPoint(x: (a.x + (b.x - a.x) * part) * screen.width, y: (a.y + (b.y - a.y) * part) * screen.height)
    }

    @MainActor private static func bot(_ slot: Int) -> (Dock) -> Void {
        { dock in
            let slot = min(slot, dock.ids.count - 1)
            dock.stage(hover: slot)
            dock.present(slot)
        }
    }

    static let names = ["open", "close", "interrupt", "switch", "drag", "grow"]

    static func named(_ name: String) -> Film? {
        switch name {
        case "open": Film(name: name, length: 1.1, steps: [FilmStep(at: 0.10) { bot(0)($0) }])
        case "close": Film(name: name, length: 1.0, steps: [FilmStep(at: 0.10) { $0.close() }])
        case "interrupt": Film(name: name, length: 1.9, steps: [
            FilmStep(at: 0.10) { bot(1)($0) }, FilmStep(at: 0.26) { $0.close() }, FilmStep(at: 0.42) { bot(1)($0) }, FilmStep(at: 0.54) { $0.close() }, FilmStep(at: 1.15) { bot(1)($0) }, FilmStep(at: 1.33) { $0.close() }
        ])
        case "switch": Film(name: name, length: 2.0, steps: [
            FilmStep(at: 0.10) { bot(1)($0) }, FilmStep(at: 0.70) { bot(2)($0) }, FilmStep(at: 0.82) { bot(0)($0) }, FilmStep(at: 1.40) { bot(1)($0) }
        ])
        case "grow": Film(name: name, length: 3.6, steps: [
            FilmStep(at: 0.10, act: bot(1)),
            FilmStep(at: 0.80) { Fixtures.write($0, 1, 40) }, FilmStep(at: 0.95) { Fixtures.write($0, 1, 90) }, FilmStep(at: 1.10) { Fixtures.write($0, 1, 150) }, FilmStep(at: 1.25) { Fixtures.write($0, 1, 400) },
            FilmStep(at: 1.90) { bot(2)($0) }, FilmStep(at: 2.50) { $0.show(.options) }, FilmStep(at: 3.00) { $0.show(nil) }
        ])
        case "drag": Film(name: name, length: 3.6, steps: [FilmStep(at: 3.0) { $0.drop() }], route: [
            CGPoint(x: 0.985, y: 0.6), CGPoint(x: 0.985, y: 0.3), CGPoint(x: 0.75, y: 0.03), CGPoint(x: 0.3, y: 0.04), CGPoint(x: 0.02, y: 0.45), CGPoint(x: 0.015, y: 0.8)
        ])
        default: nil
        }
    }
}

struct Trace: Codable {
    var t: Double
    var low: Double
    var high: Double
    var depth: Double
    var openness: Double
    var content: Double
    var layers: [Double]
}

@MainActor
enum Studio {
    static func ready(_ dock: Dock, _ camera: Camera) {
        for _ in 0..<3 { camera.settle(3); dock.finish() }
        guard let slot = dock.stage.open else { return }
        let (sheet, kept) = (dock.sheet, dock.intent.pinned)
        dock.close()
        dock.finish()
        if kept { dock.present(slot, sheet: sheet) } else { dock.rest(on: slot) }
        for _ in 0..<3 { camera.settle(3); dock.finish() }
    }

    static func render(_ scene: Scene, to path: String, scale: Double, crop: Bool) -> Bool {
        let camera = Camera(size: scene.desk.size, scale: scale, view: DeskView(scene: scene))
        ready(scene.dock, camera)
        camera.settle(3)
        return Camera.write(camera.shoot(crop: crop ? frame(of: scene) : nil), to: path)
    }

    private static func frame(of scene: Scene) -> CGRect {
        let layout = scene.dock.stage.layout
        let origin = layout.origin(on: CGRect(origin: .zero, size: scene.desk.size))
        let whole = CGRect(x: origin.x, y: scene.desk.size.height - origin.y - layout.window.height, width: layout.window.width, height: layout.window.height)
        let middle = layout.isTop ? whole.minX + (layout.trayLow + layout.trayHigh) / 2 : whole.minY + (layout.trayLow + layout.trayHigh) / 2
        let area = layout.isTop
            ? CGRect(x: middle - 450, y: whole.minY, width: 900, height: whole.height)
            : CGRect(x: whole.minX, y: middle - max(379, layout.dialogLength / 2 + 40), width: whole.width, height: max(758, layout.dialogLength + 80))
        return area.intersection(whole)
    }

    static func film(_ film: Film, placement: Placement, desk: Desk, words: Words, fps: Double, scale: Double, into folder: String, reduced: Bool, solo: Bool = false) -> Bool {
        guard let scene = Scene.make(film.name == "close" ? "open" : "hover", placement: placement, desk: desk, words: words, solo: solo) else { return false }
        let dock = scene.dock
        dock.setReduced(reduced)
        if film.name != "close" { dock.pointer(at: CGPoint(x: -500, y: -500)); dock.finish() }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let camera = Camera(size: desk.size, scale: scale, view: DeskView(scene: scene))
        ready(dock, camera)
        var steps = film.steps
        var traces: [Trace] = []
        let crop = film.route.isEmpty ? frame(of: scene) : nil
        if !film.route.isEmpty {
            let layout = dock.stage.layout
            let high = layout.toWindow(layout.trayHigh + layout.gripLead, layout.gripLead)
            let origin = layout.origin(on: CGRect(origin: .zero, size: desk.size))
            dock.grab(at: CGPoint(x: origin.x + high.x, y: desk.size.height - origin.y - layout.window.height + high.y))
        }
        for n in 0..<Int(film.length * fps) {
            let t = Double(n) / fps
            while let step = steps.first, step.at <= t { step.act(dock); steps.removeFirst() }
            if dock.drag != nil, let point = film.pull(t, on: desk.size) { dock.drag(to: point) }
            if n > 0 { dock.step(1 / fps) }
            camera.settle()
            guard Camera.write(camera.shoot(crop: crop), to: folder + String(format: "/%04d.png", n)) else { return false }
            let f = dock.stage.frame
            traces.append(Trace(t: t, low: f.boxLow, high: f.boxHigh, depth: f.boxDepth, openness: f.openness, content: f.contentOpacity, layers: dock.stage.layout.slots.indices.map { dock.stage.opacity(of: $0) }))
        }
        guard let data = try? JSONEncoder().encode(traces) else { return false }
        return (try? data.write(to: URL(fileURLWithPath: folder + "/trace.json"))) != nil
    }
}

import AppKit
import SwiftUI

enum Build {
    static let version = "0.2.0"
}

@MainActor
enum Bench {
    static func run() {
        guard let scene = Scene.make("hover", placement: .right, desk: .desktop, words: Words(chinese: false)) else { return }
        let dock = scene.dock
        for bot in dock.store.bots {
            let long = (0..<8).flatMap { n in Fixtures.reading(dock.words).lines + Fixtures.talk(dock.words, n).lines }
            dock.store.readings[bot.chat!] = Reading(talk: Talk(lines: long))
        }
        let layout = dock.stage.layout
        dock.present(0)
        var path = 0.0
        var frames = 0
        while !dock.stage.still {
            dock.step(1 / 120)
            let began = DispatchTime.now().uptimeNanoseconds
            _ = DockPath(layout: layout).body(dock.stage.frame)
            path += Double(DispatchTime.now().uptimeNanoseconds - began) / 1e6
            frames += 1
        }
        dock.close()
        dock.finish()
        let camera = Camera(size: layout.window, scale: 1, view: DockView(dock: dock, store: dock.store))
        var costs: [Double] = []
        var mounts: [Double] = []
        let spent = { () -> Double in
            let began = DispatchTime.now().uptimeNanoseconds
            camera.lay()
            return Double(DispatchTime.now().uptimeNanoseconds - began) / 1e6
        }
        for slot in [0, 1, 2] {
            dock.stage(hover: slot)
            dock.step(1 / 120)
            mounts.append(spent())
            dock.present(slot)
            while !dock.stage.still {
                dock.step(1 / 120)
                costs.append(spent())
            }
        }
        costs.sort()
        print(String(format: "shape per frame   %.3f ms", path / Double(max(1, frames))))
        print(String(format: "layout per frame  median %.2f ms, 95%% %.2f ms, worst %.2f ms, %d frames", costs[costs.count / 2], costs[costs.count * 95 / 100], costs.last ?? 0, costs.count))
        print(String(format: "getting a chat ready on hover, before it opens: worst %.1f ms", mounts.max() ?? 0))
        print("budget            8.33 ms at 120 Hz, 16.67 ms at 60 Hz. Drawing on the GPU is not counted.")
    }
}

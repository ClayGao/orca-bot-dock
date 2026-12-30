import AppKit

struct FrameCount {
    private(set) var gaps: [Double] = []
    private var last: Double?
    let period: Double

    init(period: Double) { self.period = period }

    mutating func begin() { last = nil }

    mutating func frame(at time: Double) {
        if let last, time > last { gaps.append(time - last) }
        last = time
    }

    var dropped: Int { gaps.reduce(0) { $0 + max(0, Int(($1 / period).rounded()) - 1) } }
    var shown: Int { gaps.count }
    var share: Double { shown + dropped == 0 ? 0 : Double(dropped) / Double(shown + dropped) }
    var worst: Double { gaps.max() ?? 0 }
}

func cpuSeconds() -> Double {
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    let parts = [usage.ru_utime, usage.ru_stime].map { Double($0.tv_sec) + Double($0.tv_usec) / 1e6 }
    return parts[0] + parts[1]
}

@MainActor
final class Measure: NSObject, NSApplicationDelegate {
    private static var keep: Measure?
    private let path: String
    private var panel: PanelController?

    private init(_ path: String) { self.path = path }

    static func run(to path: String) {
        let measure = Measure(path)
        keep = measure
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.delegate = measure
        app.run()
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        Task { await go() }
    }

    private func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private func go() async {
        let store = Fixtures.store(.system(), bots: 3)
        let dock = Dock(store: store, placement: .right, surroundings: PanelController.surroundings(display: nil), shown: false)
        let panel = PanelController(dock: dock, display: nil)
        panel.watchesPointer = false
        self.panel = panel
        var lines = ["Bot Dock \(Build.version), sample data"]
        var count = FrameCount(period: 1.0 / 60)
        var active = false
        panel.onFrame = { link in
            if !active { return }
            count.frame(at: link.timestamp)
        }
        panel.show()
        let rate = NSScreen.screens.first?.maximumFramesPerSecond ?? 60
        await pause(1.2)
        for place in [Placement.right, .left, .top] {
            dock.place(place)
            await pause(1.2)
            count = FrameCount(period: 1 / Double(rate))
            for turn in 0..<8 {
                active = true
                count.begin()
                dock.present(turn % 3)
                await pause(turn % 2 == 0 ? 0.9 : 0.2)
                dock.close()
                await pause(0.7)
                active = false
            }
            lines.append(String(format: "%@  %d Hz  %d frames  %d dropped (%.1f%%)  worst gap %.1f ms", place.rawValue, rate, count.shown, count.dropped, count.share * 100, count.worst * 1000))
        }
        await pause(1)
        let (cpu, clock) = (cpuSeconds(), Date())
        await pause(10)
        lines.append(String(format: "idle CPU over 10 s, no orca calls: %.2f%% of one core", (cpuSeconds() - cpu) / Date().timeIntervalSince(clock) * 100))
        let text = lines.joined(separator: "\n") + "\n"
        try? text.write(toFile: path, atomically: true, encoding: .utf8)
        print(text)
        exit(0)
    }
}

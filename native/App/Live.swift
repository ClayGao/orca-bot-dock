import AppKit

struct Prefs: Codable, Equatable {
    var place = Placement.right
    var display: String?
    var hidden = false
    var spots: [String: Double]?
    var size: [Double]?
    var usual: [Double]?

    static func size(_ value: [Double]?) -> CGSize? {
        guard let value, value.count == 2, value.allSatisfy({ $0.isFinite && $0 > 0 && $0 < 10_000 }) else { return nil }
        return CGSize(width: value[0], height: value[1])
    }

    var places: [Placement: Double] {
        Dictionary(uniqueKeysWithValues: (spots ?? [:]).compactMap { key, value in
            Placement(rawValue: key).flatMap { value.isFinite ? ($0, clamp(value, 0, 1)) : nil }
        })
    }

    static func load(_ path: String) -> Prefs {
        guard let data = FileManager.default.contents(atPath: path) else { return Prefs() }
        return (try? JSONDecoder().decode(Prefs.self, from: data)) ?? Prefs()
    }

    func save(_ path: String) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
    }
}

@MainActor
final class Live: NSObject, NSApplicationDelegate {
    private static var keep: Live?
    private let store: Store
    private let dock: Dock
    private let life: Lifeline
    private let control: Control
    private let prefsPath: String
    private let orcaPid: pid_t
    private let headless: Bool
    private let build: String
    private var prefs: Prefs { didSet { if prefs != oldValue { prefs.save(prefsPath) } } }
    private var panel: PanelController?
    private let lock: Int32

    static func run(state: String, key: String, orcaPid: pid_t, orca: String, build: String, headless: Bool) {
        try? FileManager.default.createDirectory(atPath: state, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard let lock = Control.lock(state + "/lock") else {
            FileHandle.standardError.write(Data("another Bot Dock holds \(state)\n".utf8))
            exit(75)
        }
        let live = Live(state: state, key: key, orcaPid: orcaPid, orca: orca, build: build, headless: headless, lock: lock)
        keep = live
        let app = NSApplication.shared
        app.setActivationPolicy(headless ? .prohibited : .accessory)
        app.delegate = live
        app.run()
    }

    private init(state: String, key: String, orcaPid: pid_t, orca: String, build: String, headless: Bool, lock: Int32) {
        self.build = build
        self.lock = lock
        self.orcaPid = orcaPid
        self.headless = headless
        prefsPath = state + "/prefs.json"
        prefs = Prefs.load(prefsPath)
        let runner = OrcaRunner(path: orca, onlyReads: headless)
        let bin = PasteBin(folder: headless ? nil : URL(fileURLWithPath: state + "/pasted"))
        store = Store(runner: runner, words: .system(), bin: bin)
        let around = headless ? Surroundings(screen: CGSize(width: 1440, height: 900)) : PanelController.surroundings(display: prefs.display)
        dock = Dock(store: store, placement: prefs.place, spots: prefs.places, size: Prefs.size(prefs.size), usual: Prefs.size(prefs.usual) ?? Size.large, surroundings: around, reduced: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, shown: false)
        control = Control(path: state + "/s")
        life = Lifeline(runner: runner, key: key) { Live.leave() }
        super.init()
        DispatchQueue.global(qos: .utility).async { bin.sweep() }
    }

    private static func leave() {
        keep?.control.shut()
        keep?.store.quit()
        exit(0)
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        dock.onPlace = { [weak self] place, spots in
            guard let self else { return }
            var next = self.prefs
            next.place = place
            next.spots = spots.isEmpty ? nil : Dictionary(uniqueKeysWithValues: spots.map { ($0.rawValue, $1) })
            self.prefs = next
        }
        dock.onSize = { [weak self] size, usual in
            guard let self else { return }
            var next = self.prefs
            next.size = size.map { [$0.width, $0.height] }
            next.usual = [usual.width, usual.height]
            self.prefs = next
        }
        dock.onHide = { [weak self] in self?.setHidden(true) }
        dock.onOpenOrca = { [weak self] in self?.raiseOrca() }
        control.onArrive = { [weak self] in self?.life.workerArrived() }
        control.onLeave = { [weak self] in self?.life.workerLeft() }
        control.onLine = { [weak self] in self?.obey($0) }
        guard control.listen() else {
            FileHandle.standardError.write(Data("could not open the control socket\n".utf8))
            exit(73)
        }
        life.follow(pid: orcaPid)
        life.begin()
        store.onOpenInOrca = { [weak self] in self?.raiseOrca() }
        store.onOpenLink = { [weak self] in self?.follow($0) }
        store.start()
        guard !headless else { return }
        let panel = PanelController(dock: dock, display: prefs.display)
        self.panel = panel
        dock.onDisplay = { [weak self] in self?.prefs.display = panel.choose(display: $0) }
        panel.show()
        if prefs.hidden { dock.setVisible(false) }
    }

    private func raiseOrca() {
        dock.close()
        guard !headless else { return }
        NSRunningApplication(processIdentifier: orcaPid)?.activate()
    }

    private func follow(_ link: URL) {
        guard !headless, link.scheme == "orca", let app = NSRunningApplication(processIdentifier: orcaPid)?.bundleURL else { return }
        NSWorkspace.shared.open([link], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }

    private func setHidden(_ on: Bool) {
        prefs.hidden = on
        dock.setVisible(!on)
        if headless { dock.finish() }
    }

    private func obey(_ line: String) -> String? {
        let words = line.split(separator: " ").map(String.init)
        switch words.first {
        case "hello": break
        case "nudge":
            store.nudge()
            return nil
        case "place":
            if words.count == 2, let place = Placement(rawValue: words[1]) {
                setHidden(false)
                dock.place(place)
            }
        case "toggle": setHidden(!prefs.hidden)
        case "show": setHidden(false)
        case "open":
            setHidden(false)
            dock.present(0)
        case "close": dock.close()
        case "hide": setHidden(true)
        case "quit":
            DispatchQueue.main.async { MainActor.assumeIsolated { Live.leave() } }
        default: return #"{"ok":false}"#
        }
        return #"{"ok":true,"pid":\#(getpid()),"place":"\#(prefs.place.rawValue)","hidden":\#(prefs.hidden),"build":"\#(build)","phase":"\#(store.phase)","bots":\#(store.bots.count),"pictures":\#(store.bots.filter { $0.image != nil }.count),"chats":\#(store.bots.reduce(0) { $0 + $1.chats.count }),"read":\#(store.readings.values.filter { $0.talk != nil }.count),"waiting":\#(store.waiting),"questions":\#(store.inquiries.values.filter { $0.question != nil }.count)}"#
    }
}

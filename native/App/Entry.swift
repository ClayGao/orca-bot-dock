import AppKit

struct Options {
    private(set) var values: [String: String] = [:]
    private(set) var flags: Set<String> = []

    init?(_ args: [String], values known: Set<String>, flags switches: Set<String>) {
        var rest = args[...]
        while let arg = rest.popFirst() {
            guard arg.hasPrefix("--") else { return nil }
            let name = String(arg.dropFirst(2))
            if switches.contains(name) {
                flags.insert(name)
            } else if known.contains(name), let value = rest.popFirst(), values[name] == nil {
                values[name] = value
            } else {
                return nil
            }
        }
    }

    subscript(_ name: String) -> String? { values[name] }
}

@MainActor
enum Entry {
    nonisolated static let usage = """
    bot-dock --render <scene|all> --out <file|folder> [--place left|right|top] [--desk desktop|laptop] [--lang en|zh] [--scale 1|2] [--crop] [--solo]
    bot-dock --film open|close|interrupt|switch|drag|grow --out <folder> [--place ...] [--desk ...] [--lang ...] [--fps 60] [--reduced] [--solo]
    bot-dock --showcase chat|ask|busy|files|left|top|paired|options|ring-hover|ring-first|ring-reply|ring-picture|ring-last|ring-one --out <file> [--place left|right|top] [--night] [--scale 2] [--crop 576x384]
    bot-dock --showcase hero|drag|walk|sweep|list --out <folder> [--place left|right|top] [--night] [--reduced] [--scale 1.5] [--fps 60]
    bot-dock --bench
    bot-dock --version
    bot-dock --live --state <folder> --plugin <key> --orca-pid <pid> [--orca <path>] [--headless]
    bot-dock --measure <file>        shows a window

    """

    static func start(_ args: [String]) {
        switch args.first {
        case "--version": print(Build.version)
        case "--render": render(args)
        case "--film": film(args)
        case "--showcase": showcase(args)
        case "--bench": offscreen(); Bench.run()
        case "--live": live(Array(args.dropFirst()))
        case "--measure": measure(args)
        default: fail()
        }
    }

    nonisolated static func fail(_ text: String = usage) -> Never {
        FileHandle.standardError.write(Data(text.utf8))
        exit(64)
    }

    private static func offscreen() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        Look.shadowSign = -1
    }

    private static func look(_ options: Options) -> (Placement, Desk, Words, Double) {
        guard let place = Placement(rawValue: options["place"] ?? "right"),
              let desk = ["desktop": Desk.desktop, "laptop": Desk.laptop][options["desk"] ?? "desktop"],
              let words = ["en": Words(chinese: false), "zh": Words(chinese: true)][options["lang"] ?? "en"],
              let scale = Double(options["scale"] ?? "1"), scale == 1 || scale == 2 else { fail() }
        return (place, desk, words, scale)
    }

    private static func render(_ args: [String]) {
        guard let options = Options(args, values: ["render", "out", "place", "desk", "lang", "scale"], flags: ["crop", "solo"]),
              let name = options["render"], let out = options["out"] else { fail() }
        let (place, desk, words, scale) = look(options)
        offscreen()
        let names = name == "all" ? Scene.names : [name]
        for one in names {
            guard let scene = Scene.make(one, placement: place, desk: desk, words: words, solo: options.flags.contains("solo")) else { fail("unknown scene \(one)\n") }
            let path = name == "all" ? "\(out)/\(one).png" : out
            guard Studio.render(scene, to: path, scale: scale, crop: options.flags.contains("crop")) else { fail("could not write \(path)\n") }
        }
    }

    private static func film(_ args: [String]) {
        guard let options = Options(args, values: ["film", "out", "place", "desk", "lang", "scale", "fps"], flags: ["reduced", "solo"]),
              let film = options["film"].flatMap(Film.named), let out = options["out"], let fps = Double(options["fps"] ?? "60"), (10...240).contains(fps) else { fail() }
        let (place, desk, words, scale) = look(options)
        offscreen()
        guard Studio.film(film, placement: place, desk: desk, words: words, fps: fps, scale: scale, into: out, reduced: options.flags.contains("reduced"), solo: options.flags.contains("solo")) else { fail("could not write the film\n") }
    }

    private static func showcase(_ args: [String]) {
        guard let options = Options(args, values: ["showcase", "out", "scale", "fps", "crop", "place"], flags: ["night", "reduced"]),
              let name = options["showcase"], let out = options["out"],
              let scale = Double(options["scale"] ?? "2"), (1...4).contains(scale),
              let fps = Double(options["fps"] ?? "60"), (10...240).contains(fps) else { fail() }
        let sides = options["crop"].map { $0.split(separator: "x").compactMap { Double($0) } }
        if let sides, sides.count != 2 || !(100...Showcase.desk.size.width).contains(sides[0]) || !(100...Showcase.desk.size.height).contains(sides[1]) { fail() }
        let place = options["place"].flatMap(Placement.init)
        guard options["place"] == nil || place != nil else { fail() }
        offscreen()
        guard let show = Showcase.make(name, night: options.flags.contains("night"), place: place) else { fail() }
        show.dock.setReduced(options.flags.contains("reduced"))
        let done = Showcase.films.contains(name)
            ? show.film(name, fps: fps, scale: scale, into: out)
            : show.still(to: out, scale: scale, crop: sides.map { CGSize(width: $0[0], height: $0[1]) })
        guard done else { fail("could not write \(out)\n") }
    }

    private static func live(_ args: [String]) {
        guard let options = Options(args, values: ["state", "plugin", "orca-pid", "orca", "build"], flags: ["headless"]),
              let state = options["state"], state.hasPrefix("/"),
              let key = options["plugin"], Commands.isPluginKey(key),
              let pid = options["orca-pid"].flatMap({ pid_t($0) }), pid > 1 else { fail() }
        let orca = options["orca"] ?? OrcaRunner.defaultPath
        guard orca.hasPrefix("/") else { fail() }
        let build = options["build"] ?? "none"
        guard Commands.fits(build, "[0-9a-z]{1,64}") else { fail() }
        Live.run(state: state, key: key, orcaPid: pid, orca: orca, build: build, headless: options.flags.contains("headless"))
    }

    private static func measure(_ args: [String]) {
        guard args.count == 2, !args[1].hasPrefix("--") else { fail() }
        Measure.run(to: args[1])
    }
}

import AppKit
import Observation
import SwiftUI

@MainActor
@Observable
final class Cursor {
    var point: CGPoint?
}

@MainActor
struct Showcase {
    static let desk = Desk(size: CGSize(width: 960, height: 600), notch: nil)
    static let stills = ["chat", "ask", "busy", "files", "left", "top", "paired", "options"]
    static let rings = ["ring-hover": 0, "ring-first": 0, "ring-reply": 1, "ring-picture": 2, "ring-last": 3, "ring-one": 0]
    static let films = ["hero", "drag"] + rails
    static let rails = ["walk", "sweep", "list"]

    let dock: Dock
    let night: Bool
    let cursor = Cursor()

    static func make(_ name: String, night: Bool, place asked: Placement? = nil) -> Showcase? {
        let store = store(rails.contains(name) ? 6 : talks.count)
        if name == "ring-one" { store.bots = Array(store.bots.prefix(1)) }
        let place = asked ?? Placement(rawValue: name) ?? .right
        let open: Int? = ["chat": 0, "ask": 1, "busy": 0, "files": 2, "left": 0, "top": 2, "paired": 3, "options": 2][name] ?? rings[name]
        guard open != nil || films.contains(name) else { return nil }
        if name == "chat" { store.drafts[store.bots[0].id] = "Great, merge it once the last one passes." }
        if name == "busy" {
            let chat = store.bots[0].chat!
            store.letters = [Outgoing(id: UUID(), chat: chat, text: "And post the new time in the team notes.", delivery: .sent(queued: true))]
            store.drafts[store.bots[0].id] = "Wait, keep the old key for one more day."
        }
        if name == "files" {
            store.drafts[store.bots[2].id] = "Use this picture at the top."
            store.files[store.bots[2].id] = [
                Enclosure(path: "/Users/me/orca-paste.png", pasted: true, image: Fixtures.picture()),
                Enclosure(path: "/Users/me/Documents/release plan.pdf")
            ]
        }
        let dock = Dock(store: store, placement: place, surroundings: Surroundings(screen: desk.size))
        if let open, name == "ring-hover" { dock.rest(on: open) } else if let open { dock.present(open, sheet: name == "options" ? .options : nil) }
        dock.finish()
        return Showcase(dock: dock, night: night)
    }

    private static func store(_ count: Int) -> Store {
        let store = Store(runner: NoRunner(), words: Words(chinese: false))
        store.phase = .ready
        for n in 0..<count {
            let host = n == 3 ? Host(on: "studio", name: "Studio Mac") : nil
            var bot = Bot(id: Fixtures.id(n + 1), name: Fixtures.english[n], host: host, tint: n)
            bot.chats = [
                ChatRecord(id: ChatRef(Fixtures.id(100 + n * 10), on: host?.on), title: "", home: true, at: 2),
                ChatRecord(id: ChatRef(Fixtures.id(101 + n * 10), on: host?.on), title: "Weekly cleanup", home: false, at: 1)
            ]
            bot.chat = bot.chats[0].id
            bot.working = n == 0
            store.bots.append(bot)
            store.readings[bot.chat!] = Reading(talk: talks[n % talks.count])
        }
        store.inquiries[question.key] = Inquiry(question: question)
        store.bots[1].asks = [Ask(text: question.decisions[0].prompt, more: 0, chat: store.bots[1].chat, key: question.key, number: question.number, title: question.title)]
        store.bots[2].image = Fixtures.picture()
        return store
    }

    private static let question: Question = {
        var question = Question(key: AskKey(uid: Fixtures.id(900), event: "e8", on: nil), number: 27, title: "Old feature flags", chat: ChatRef(Fixtures.id(110)))
        question.background = "The **billing page** still reads `legacy_totals`."
        question.decisions = [Decision(prompt: "What should I do with the last flag?", options: [
            Choice(label: "Keep it until the next release", detail: "Nothing changes. I will remind you."),
            Choice(label: "Remove it now", detail: "I change the billing page first, then remove it.")
        ], recommended: 0)]
        return question
    }()

    private func answer(_ state: ReplyState?) {
        let store = dock.store
        let key = Self.question.key
        guard store.replies[key]?.state != state else { return }
        store.replies[key] = state.map { Reply(question: Self.question, picks: [Pick(options: [0])], state: $0) }
        store.picks[key] = state == nil ? nil : [Pick(options: [0])]
        store.bots[1].sending = store.replies[key]?.going ?? false
        store.bots[1].asks[0].done = state == .sent(queued: false)
    }

    static let reply = "Will do. Two of the three checks have passed, and the last one needs about a minute."

    private static let talks = [
        Talk(lines: [
            .mine("Why is the nightly build so slow?"),
            .bot("The cache key changes on every run, so nothing is reused. With a stable key:\n\n- **Before:** 14 minutes\n- **After:** 5 minutes"),
            .mine("Nice. Tell me when it is green."),
            .bot(reply)
        ], working: true),
        Talk(lines: [
            .mine("Clean up the old feature flags."),
            .bot("Eleven were unused, so I removed them. One is still read by the **billing page**.")
        ]),
        Talk(lines: [
            .mine("Draft the notes for 2.4."),
            .bot("Here is a first version:\n\n1. **Faster search**, about twice as quick\n2. **Dark charts** on the reports page\n3. Fewer emails about finished exports")
        ]),
        Talk(lines: [
            .mine("Did the backup finish?"),
            .bot("Yes, at 02:10. It is **48 GB** with no errors."),
            .mine("How many copies do we keep?"),
            .bot("Seven days and four weeks. I removed the oldest one to make room.")
        ])
    ]

    private static func words(_ letters: Int) -> String {
        guard letters < reply.count else { return reply }
        return reply.prefix(letters).split(separator: " ").dropLast().joined(separator: " ")
    }

    private func say(_ letters: Int) {
        guard let chat = dock.store.bots[0].chat, var talk = dock.store.readings[chat]?.talk else { return }
        talk.lines = Array(talk.lines.prefix(3))
        if letters > 0 { talk.lines.append(.bot(Self.words(letters))) }
        if dock.store.readings[chat]?.talk != talk { dock.store.readings[chat] = Reading(talk: talk) }
    }

    private func onScreen(_ u: Double, _ v: Double) -> CGPoint {
        let layout = dock.stage.layout
        let origin = layout.origin(on: CGRect(origin: .zero, size: Self.desk.size))
        let at = layout.toWindow(u, v)
        return CGPoint(x: origin.x + at.x, y: Self.desk.size.height - origin.y - layout.window.height + at.y)
    }

    private func inWindow(_ point: CGPoint) -> CGPoint {
        let zero = onScreen(0, 0)
        let base = dock.stage.layout.toWindow(0, 0)
        return CGPoint(x: point.x - zero.x + base.x, y: point.y - zero.y + base.y)
    }

    private func tile(_ slot: Int) -> CGPoint {
        let at = onScreen(dock.stage.layout.slots[slot].center, dock.stage.layout.trayDepth / 2)
        return CGPoint(x: at.x + 2, y: at.y + 5)
    }

    private struct Mark {
        var at: Double
        var point: CGPoint
        var held = false
    }

    private static func point(_ marks: [Mark], _ t: Double) -> (CGPoint, Bool) {
        guard let next = marks.firstIndex(where: { $0.at > t }) else { return (marks.last!.point, false) }
        guard next > 0 else { return (marks[0].point, false) }
        let (a, b) = (marks[next - 1], marks[next])
        let part = smoothstep(0, 1, (t - a.at) / (b.at - a.at))
        return (CGPoint(x: a.point.x + (b.point.x - a.point.x) * part, y: a.point.y + (b.point.y - a.point.y) * part), b.held)
    }

    private func acts(_ name: String) -> [FilmStep] {
        switch name {
        case "walk":
            [(1.5, 1), (2.2, 2), (2.9, 0), (3.6, 5), (4.3, 2), (4.4, 0), (5.1, 0)].map { at, slot in FilmStep(at: at) { $0.click(slot: slot) } }
        case "list":
            [
                FilmStep(at: 0.1) { $0.click(slot: 2) },
                FilmStep(at: 0.8) { $0.store.bots.swapAt(2, 4); $0.sync() },
                FilmStep(at: 1.4) { $0.store.bots.remove(at: 0); $0.sync() },
                FilmStep(at: 2.0) { $0.store.bots.remove(at: 3); $0.sync() }
            ]
        default: []
        }
    }

    private func marks(_ name: String) -> [Mark] {
        let rest = CGPoint(x: 560, y: 470)
        func path(_ stops: [(Double, Int)]) -> [Mark] { stops.map { Mark(at: $0.0, point: tile($0.1)) } }
        if name == "walk" { return path([(0, 0), (0.7, 0), (0.75, 1), (2.1, 1), (2.15, 2), (2.8, 2), (2.85, 0), (3.5, 0), (3.55, 5), (4.2, 5), (4.25, 2), (4.32, 2), (4.38, 0), (5.2, 0)]) }
        if name == "sweep" { return path([(0, 0), (0.6, 0), (1.0, 5), (1.7, 5), (2.6, 0), (3.3, 0), (4.6, 5), (5.2, 5)]) }
        if name == "list" { return [Mark(at: 0, point: rest), Mark(at: 2.0, point: rest)] }
        let option = CGPoint(x: 690, y: 328)
        if name == "hero" {
            return [
                Mark(at: 0.5, point: rest), Mark(at: 1.2, point: tile(0)), Mark(at: 4.3, point: tile(0)), Mark(at: 4.6, point: tile(1)),
                Mark(at: 6.2, point: tile(1)), Mark(at: 6.9, point: option), Mark(at: 11.4, point: option), Mark(at: 12.1, point: CGPoint(x: 400, y: 500)), Mark(at: 12.4, point: CGPoint(x: 400, y: 500)), Mark(at: 13.0, point: rest)
            ]
        }
        let layout = dock.stage.layout
        let grip = onScreen(layout.trayHigh + layout.gripLead, layout.gripLead)
        let above = CGPoint(x: 640, y: 14)
        return [
            Mark(at: 0.4, point: rest), Mark(at: 1.0, point: grip), Mark(at: 1.3, point: grip),
            Mark(at: 2.0, point: CGPoint(x: 935, y: 338), held: true), Mark(at: 2.9, point: above, held: true), Mark(at: 3.5, point: above, held: true),
            Mark(at: 4.3, point: above), Mark(at: 5.2, point: CGPoint(x: 935, y: 338), held: true), Mark(at: 5.9, point: grip, held: true), Mark(at: 6.2, point: grip, held: true),
            Mark(at: 6.7, point: grip), Mark(at: 7.3, point: rest)
        ]
    }

    func film(_ name: String, fps: Double, scale: Double, into folder: String) -> Bool {
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let camera = Camera(size: Self.desk.size, scale: scale, view: ShowcaseView(show: self))
        var now = 0.0
        dock.clock = { now }
        Studio.ready(dock, camera)
        var marks = marks(name)
        let length = marks.last!.at + 0.8
        if name == "hero" { say(0) }
        var steps = acts(name)
        for n in 0..<Int(length * fps) {
            let t = Double(n) / fps
            now = t
            let (point, held) = Self.point(marks, t)
            if held, dock.drag == nil {
                dock.grab(at: point)
            } else if !held, dock.drag != nil {
                dock.drop()
                dock.pointer(at: inWindow(point))
            }
            if cursor.point != point {
                cursor.point = point
                if dock.drag != nil { dock.drag(to: point) } else { dock.pointer(at: inWindow(point)) }
            }
            if name == "drag", !held, t > 3.6, t < 4.2, dock.stage.still {
                let layout = dock.stage.layout
                let grip = onScreen(layout.trayHigh + layout.gripLead, layout.gripLead)
                for i in marks.indices where marks[i].at == 4.3 { marks[i].point = grip }
            }
            while let step = steps.first, step.at <= t { step.act(dock); steps.removeFirst() }
            dock.wake()
            if name == "hero", t > 2.1 {
                let shown = min(Self.reply.count, Int((t - 2.1) / 0.45 + 1) * 24)
                say(t > 12 ? 0 : shown)
                answer(t < 7.3 ? nil : t < 8.3 ? .holding(3) : t < 9.3 ? .holding(2) : t < 10.3 ? .holding(1) : t < 10.6 ? .sending : t < 12.9 ? .sent(queued: false) : nil)
            }
            if n > 0 { dock.step(1 / fps) }
            camera.settle(2)
            guard Camera.write(camera.shoot(), to: folder + String(format: "/%04d.png", n)) else { return false }
        }
        return true
    }

    func still(to path: String, scale: Double, crop: CGSize?) -> Bool {
        let camera = Camera(size: Self.desk.size, scale: scale, view: ShowcaseView(show: self))
        Studio.ready(dock, camera)
        camera.settle(3)
        return Camera.write(camera.shoot(crop: crop.map(frame)), to: path)
    }

    private func frame(_ size: CGSize) -> CGRect {
        let (all, box) = (Self.desk.size, dock.stage.frame)
        let middle = onScreen((min(box.boxLow, box.trayLow) + max(box.boxHigh, box.trayHigh)) / 2, 0)
        let x = switch dock.placement {
        case .left: 0.0
        case .right: all.width - size.width
        case .top: middle.x - size.width / 2
        }
        let y = dock.placement == .top ? 0 : clamp(middle.y - size.height / 2, 0, all.height - size.height)
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }
}

struct ShowcaseView: View {
    let show: Showcase

    var body: some View {
        let layout = show.dock.stage.layout
        let size = Showcase.desk.size
        let origin = layout.origin(on: CGRect(origin: .zero, size: size))
        ZStack(alignment: .topLeading) {
            Wallpaper(night: show.night)
            Editor(night: show.night).frame(width: 640, height: 448).offset(x: 84, y: 82)
            MenuBar(night: show.night)
            DockView(dock: show.dock, store: show.dock.store).offset(x: origin.x, y: size.height - origin.y - layout.window.height)
            if let point = show.cursor.point { Arrow().offset(x: point.x, y: point.y) }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }
}

struct Wallpaper: View {
    let night: Bool

    private func tone(_ day: UInt32, _ dark: UInt32) -> Color { Color(hex: night ? dark : day) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [tone(0x8FC3DE, 0x3A4A86), tone(0xF6DFC4, 0xC58FA8)], startPoint: .top, endPoint: .bottom)
            Circle().fill(tone(0xFFF3DC, 0xEDE6FA)).frame(width: 36, height: 36).offset(x: 24, y: 35)
            hill([(0, 330), (170, 250), (330, 345), (520, 230), (700, 330), (860, 235), (960, 290)], tone(0xA9C3CB, 0x7A6BA4))
            hill([(0, 420), (150, 380), (320, 440), (500, 370), (690, 430), (850, 360), (960, 400)], tone(0x6FA3A6, 0x5C5A96))
            hill([(0, 500), (200, 520), (420, 470), (640, 525), (820, 470), (960, 500)], tone(0x3F7F84, 0x434880))
            hill([(0, 565), (240, 545), (480, 580), (720, 550), (960, 575)], tone(0x26606A, 0x2F3566))
        }
    }

    private func hill(_ tops: [(Double, Double)], _ color: Color) -> some View {
        Path { path in
            path.move(to: CGPoint(x: 0, y: 600))
            path.addLine(to: CGPoint(x: tops[0].0, y: tops[0].1))
            for (a, b) in zip(tops, tops.dropFirst()) {
                let middle = (a.0 + b.0) / 2
                path.addCurve(to: CGPoint(x: b.0, y: b.1), control1: CGPoint(x: middle, y: a.1), control2: CGPoint(x: middle, y: b.1))
            }
            path.addLine(to: CGPoint(x: 960, y: 600))
            path.closeSubpath()
        }
        .fill(color)
    }
}

struct MenuBar: View {
    let night: Bool

    var body: some View {
        HStack(spacing: 17) {
            Text("Editor").fontWeight(.bold)
            ForEach(["File", "Edit", "View", "Window", "Help"], id: \.self) { Text($0) }
            Spacer()
            Text("Sat 10:24")
        }
        .font(.system(size: 12))
        .foregroundStyle(night ? Color.white.opacity(0.88) : Color.black.opacity(0.78))
        .padding(.horizontal, 18)
        .frame(width: 960, height: 25)
        .background(night ? Color.black.opacity(0.22) : Color.white.opacity(0.38))
    }
}

struct Editor: View {
    let night: Bool

    private static let code = [
        "import { hash } from './hash.js'",
        "",
        "// One key per set of inputs, the same on every run.",
        "export function cacheKey(files, tools) {",
        "  const parts = files",
        "    .filter((file) => !file.generated)",
        "    .map((file) => `${file.path}:${file.digest}`)",
        "    .sort()",
        "  return hash([tools.version, ...parts].join('\\n'))",
        "}",
        "",
        "export async function restore(store, key) {",
        "  const found = await store.find(key)",
        "  if (!found) return { hit: false }",
        "  await found.unpack()",
        "  return { hit: true, size: found.size }",
        "}",
        "",
        "export async function save(store, key, folder) {",
        "  if (await store.has(key)) return",
        "  await store.put(key, folder)",
        "}"
    ]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ForEach([0xFF5F57, 0xFEBC2E, 0x28C840] as [UInt32], id: \.self) { Circle().fill(Color(hex: $0)).frame(width: 11, height: 11) }
                Text("cache.js").font(.system(size: 12, weight: .medium)).foregroundStyle(ink.opacity(0.7)).padding(.leading, 12)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            .background(ink.opacity(0.05))
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(Self.code.enumerated()), id: \.offset) { at, line in
                    HStack(spacing: 18) {
                        Text("\(at + 1)").foregroundStyle(ink.opacity(0.28)).frame(width: 18, alignment: .trailing)
                        Text(painted(line))
                    }
                    .frame(height: 17.6)
                }
            }
            .font(.system(size: 11.5, design: .monospaced))
            .padding(.horizontal, 14)
            .padding(.top, 12)
            Spacer(minLength: 0)
        }
        .background(Color(hex: night ? 0x1B1D2B : 0xFCFBF8))
        .clipShape(shape)
        .overlay(shape.strokeBorder(ink.opacity(0.12), lineWidth: 0.5))
        .background(shape.fill(Color(hex: night ? 0x1B1D2B : 0xFCFBF8)).shadow(color: .black.opacity(0.28), radius: 22, y: 10 * Look.shadowSign))
    }

    private var ink: Color { night ? .white : .black }

    private func painted(_ line: String) -> AttributedString {
        var text = AttributedString(line)
        text.foregroundColor = ink.opacity(0.80)
        func paint(_ pattern: String, _ day: UInt32, _ dark: UInt32) {
            var from = line.startIndex
            while let found = line.range(of: pattern, options: .regularExpression, range: from..<line.endIndex), !found.isEmpty {
                if let range = Range(found, in: text) { text[range].foregroundColor = Color(hex: night ? dark : day) }
                from = found.upperBound
            }
        }
        paint("\\b(import|from|export|async|function|const|return|await|if)\\b", 0x9A3FB5, 0xC792EA)
        paint("\\b(true|false)\\b", 0xB35A1F, 0xF0A66B)
        paint("\\b[a-zA-Z]+(?=\\()", 0x2C6BC4, 0x82AAFF)
        paint("'[^']*'|`[^`]*`", 0x2F7D4F, 0xA5D6A0)
        paint("//.*", 0x8A8F98, 0x7E86A3)
        return text
    }
}

struct Arrow: View {
    var body: some View {
        let path = Path { path in
            path.addLines([(0, 0), (0, 16.4), (3.8, 12.8), (6.3, 18.5), (8.9, 17.4), (6.4, 11.8), (11.6, 11.8)].map { CGPoint(x: $0.0, y: $0.1) })
            path.closeSubpath()
        }
        ZStack(alignment: .topLeading) {
            path.stroke(.white, style: StrokeStyle(lineWidth: 2.4, lineJoin: .round)).shadow(color: .black.opacity(0.35), radius: 1.5, y: Look.shadowSign)
            path.fill(.black)
        }
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

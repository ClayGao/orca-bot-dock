import AppKit
import SwiftUI

struct Desk: Equatable {
    var size: CGSize
    var notch: Notch?

    static let desktop = Desk(size: CGSize(width: 1920, height: 1080), notch: nil)
    static let laptop = Desk(size: CGSize(width: 1512, height: 982), notch: Notch(width: 185, height: 32))
}

@MainActor
struct Scene {
    var dock: Dock
    var desk: Desk

    static let names = [
        "closed", "hover", "grip", "open", "waiting", "markdown", "long-chat", "long-name", "one-bot", "eight-bots", "eight-open",
        "orca-closed", "failed", "stale", "loading", "no-bots", "empty", "chats", "options", "sending", "draft", "refused", "typing", "far-waiting", "far-away", "far-unread",
        "ask-draft", "ask-three", "ask-multi", "ask-other", "ask-many", "ask-folded", "ask-holding", "ask-sending", "ask-sent", "ask-unsure", "ask-failed", "ask-changed", "ask-late", "ask-words", "ask-approval", "ask-left",
        "queued", "steer", "steered", "files", "sent-files", "drop", "far-files", "compact", "compact-refused",
        "reading", "tools", "earlier", "item", "large", "large-ask", "large-chat", "edge"
    ]

    static func make(_ name: String, placement: Placement, desk: Desk, words: Words, solo: Bool = false) -> Scene? {
        guard names.contains(name) else { return nil }
        let counts = ["one-bot": 1, "eight-bots": 8, "eight-open": 8, "loading": 0, "no-bots": 0, "orca-closed": 3]
        let store = Fixtures.store(words, bots: solo ? 1 : counts[name] ?? 3)
        if solo {
            guard ["closed", "hover", "open", "markdown", "options"].contains(name) else { return nil }
            store.bots[0].image = Fixtures.picture()
        }
        let zh = words.chinese
        var open: Int? = 0
        var sheet: Sheet?
        switch name {
        case "closed":
            open = nil
            if !solo { Fixtures.ask(store, 1) }
        case "hover", "grip": open = nil
        case "waiting":
            open = 1
            Fixtures.ask(store, 1)
        case "queued", "steered":
            let chat = store.bots[0].chat!
            store.readings[chat]?.talk?.working = true
            store.letters = [Outgoing(id: UUID(), chat: chat, text: zh ? "順便列一下要買的東西。" : "And list what to buy.", now: name == "steered", delivery: .sent(queued: true))]
        case "steer":
            store.readings[store.bots[0].chat!]?.talk?.working = true
            store.drafts[store.bots[0].id] = zh ? "等等，先不要買土，家裡還有半包。" : "Wait, don't buy soil. There is half a bag at home."
        case "files":
            store.drafts[store.bots[0].id] = zh ? "這盆是不是太擠了？" : "Is this pot too crowded?"
            store.files[store.bots[0].id] = [
                Enclosure(path: "/tmp/orca-paste.png", pasted: true, image: Fixtures.picture()),
                Enclosure(path: zh ? "/Users/me/Documents/種菜筆記.pdf" : "/Users/me/Documents/garden notes.pdf")
            ]
        case "sent-files":
            let text = zh ? "這盆是不是太擠了？" : "Is this pot too crowded?"
            store.readings[store.bots[0].chat!]?.talk?.lines.append(.mine(Attach.join(text, ["/tmp/orca-paste-1790000000000-11111111-2222-4333-8444-555555555555.png", zh ? "/Users/me/Documents/種菜筆記.pdf" : "/Users/me/Documents/garden notes.pdf"])))
        case "far-files":
            Fixtures.far(store, [0])
            store.attach([URL(fileURLWithPath: "/Users/me/garden.pdf")], to: store.bots[0].id)
        case "compact", "compact-refused":
            store.drafts[store.bots[0].id] = "/compact"
            store.agents[store.bots[0].chat!] = AgentRecord(agent: name == "compact" ? "claude" : nil)
        case "far-waiting":
            open = 1
            Fixtures.far(store, [1, 2])
            Fixtures.ask(store, 1)
        case "reading", "large": store.readings[store.bots[0].chat!] = Reading(talk: Fixtures.reading(words))
        case "large-ask":
            open = 1
            Fixtures.ask(store, 1, "ask-draft")
        case "large-chat": store.readings[store.bots[0].chat!] = Reading(talk: Talk(lines: (0..<5).flatMap { Fixtures.talk(words, $0).lines }))
        case "tools":
            var talk = Fixtures.talk(words, 0)
            talk.lines.insert(.tools([ToolUse(name: "Read", count: 2), ToolUse(name: "WebSearch", count: 1)]), at: 1)
            talk.lines += [.mine(zh ? "順便查一下這週會不會下雨。" : "Check whether it rains this week."), .tools([ToolUse(name: "Read", count: 1), ToolUse(name: "Bash", count: 7)])]
            talk.working = true
            store.readings[store.bots[0].chat!] = Reading(talk: talk)
        case "earlier":
            var talk = Fixtures.talk(words, 2)
            talk.cut = true
            store.readings[store.bots[0].chat!] = Reading(talk: talk)
        case "item":
            sheet = .item
            store.peek = Peek(number: 12, info: ItemInfo(number: 12, title: zh ? "陽台菜園" : "Balcony garden", status: "in_progress", description: zh ? "把兩個空盆子種起來。\n\n- 先種蘿蔔\n- 香菜晚兩天" : "Plant the two empty pots.\n\n- Radishes first\n- Coriander two days later", doneMeans: zh ? "兩盆都發芽，而且排好澆水的日子。" : "Both pots have sprouted and the watering days are set.", note: ""))
        case "edge": break
        case "ask-left":
            open = nil
            Fixtures.ask(store, 1, name)
        case "ask-many", "ask-folded":
            open = 1
            for n in 0..<3 { Fixtures.ask(store, 1, ["", "ask-draft", "ask-multi"][n], n: n) }
            if name == "ask-folded" { store.folded = [store.bots[1].id] }
        case "ask-approval":
            open = 1
            store.bots[1].blocked = true
            store.readings[store.bots[1].chat!]?.talk?.ask = Ask(text: zh ? "可以把「澆水提醒」加到行事曆嗎？" : "May I add “Water the pots” to the calendar?", more: 0, chat: nil, kind: .approval)
        case _ where name.hasPrefix("ask-"):
            open = 1
            Fixtures.ask(store, 1, name)
        case "far-away", "far-unread":
            open = 1
            Fixtures.far(store, [1, 2])
            for at in [1, 2] { store.bots[at].away = true }
            if name == "far-unread" { store.readings[store.bots[1].chat!] = nil }
        case "markdown": store.readings[store.bots[0].chat!] = Reading(talk: Fixtures.markdown(words))
        case "long-chat":
            let lines = (0..<14).flatMap { Fixtures.talk(words, $0).lines }
            store.readings[store.bots[0].chat!] = Reading(talk: Talk(lines: lines))
        case "long-name":
            store.bots[0].name = zh ? "每天早上幫我整理陽台植物紀錄順便提醒澆水的超長名字小幫手" : "The Extremely Thorough Balcony Garden and Weekend Market Planning Assistant"
            store.bots[0].chats[0] = ChatRecord(id: store.bots[0].chat!, title: zh ? "一個標題也非常非常長的聊天，長到一行放不下所以要截斷才行" : "A chat whose title is also far too long to fit on one line and has to be cut", home: false, at: 1)
        case "eight-bots":
            open = nil
            Fixtures.ask(store, 2)
            Fixtures.ask(store, 6, n: 1)
        case "eight-open": open = 6
        case "orca-closed": store.phase = .closed
        case "failed": store.readings[store.bots[0].chat!] = Reading(talk: nil, failure: "timeout")
        case "stale": store.readings[store.bots[0].chat!]?.failure = "timeout"
        case "loading": store.phase = .loading
        case "empty": store.readings[store.bots[0].chat!] = Reading(talk: Talk())
        case "chats": sheet = .chats
        case "options": sheet = .options
        case "sending":
            let chat = store.bots[0].chat!
            store.letters = [
                Outgoing(id: UUID(), chat: chat, text: zh ? "改成週日好了。" : "Make it Sunday instead.", delivery: .sent(queued: true)),
                Outgoing(id: UUID(), chat: chat, text: zh ? "順便列一下要買的東西。" : "And list what to buy.", delivery: .failed("timeout"))
            ]
        case "draft": store.drafts[store.bots[0].id] = zh ? "蘿蔔收完之後，同一個盆子可以馬上再種嗎？\n還是要先休息一陣子？" : "Can I replant the same pot right after the radishes?\nOr does the soil need a rest?"
        case "refused": store.drafts[store.bots[0].id] = "/clear"
        case "typing":
            var talk = Fixtures.talk(words, 0)
            talk.lines.append(.mine(zh ? "要準備哪些東西？" : "What do I need?"))
            talk.lines.append(.bot(zh ? "四樣就夠：一個深一點的盆子、培養土、**蘿蔔種" : "Four things: a deep pot, potting soil, **radish se"))
            talk.working = true
            store.readings[store.bots[0].chat!] = Reading(talk: talk)
        default: break
        }
        let dock = Dock(store: store, placement: placement, surroundings: Surroundings(screen: desk.size, notch: desk.notch))
        if name.hasPrefix("large") { dock.toggleSize() }
        if let open { dock.present(open, sheet: sheet) }
        if name == "grip" {
            let layout = dock.stage.layout
            dock.pointer(at: layout.toWindow(layout.trayHigh + layout.gripLead, layout.gripLead))
        }
        if name == "hover" { dock.stage(hover: 0) }
        dock.finish()
        if name == "drop" {
            dock.pointer(at: dock.stage.layout.toWindow(dock.stage.frame.boxCenter, dock.stage.frame.boxDepth / 2))
            _ = dock.offer(true)
        }
        if name == "edge" {
            let f = dock.stage.frame
            dock.pointer(at: dock.stage.layout.toWindow(f.boxCenter, f.boxDepth - 1))
        }
        return Scene(dock: dock, desk: desk)
    }
}

extension Dock {
    func stage(hover slot: Int) {
        let slotCenter = stage.layout.slots[slot].center
        pointer(at: stage.layout.toWindow(slotCenter, stage.layout.trayDepth / 2))
    }

    func rest(on slot: Int) {
        let real = clock
        var now = real()
        clock = { now }
        pointer(at: CGPoint(x: -500, y: -500))
        stage(hover: slot)
        now += 1
        wake()
        clock = real
    }

    func finish() {
        for _ in 0..<600 where !stage.still { step(1 / 60) }
    }
}

struct DeskView: View {
    let scene: Scene

    var body: some View {
        let layout = scene.dock.stage.layout
        let origin = layout.origin(on: CGRect(origin: .zero, size: scene.desk.size))
        ZStack(alignment: .topLeading) {
            Backdrop(desk: scene.desk)
            DockView(dock: scene.dock, store: scene.dock.store)
                .offset(x: origin.x, y: scene.desk.size.height - origin.y - layout.window.height)
            if let point = scene.dock.drag?.point {
                Circle().fill(Color.red.opacity(0.75)).frame(width: 12, height: 12).position(point)
            }
        }
        .frame(width: scene.desk.size.width, height: scene.desk.size.height, alignment: .topLeading)
        .clipped()
    }
}

struct Backdrop: View {
    let desk: Desk

    var body: some View {
        let bar = desk.notch?.height ?? 25
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.71, green: 0.78, blue: 0.84), Color(red: 0.86, green: 0.82, blue: 0.78)], startPoint: .topLeading, endPoint: .bottomTrailing)
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(white: 0.98).shadow(.drop(color: .black.opacity(0.14), radius: 20)))
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(0..<16, id: \.self) { row in
                            RoundedRectangle(cornerRadius: 4).fill(Color(white: 0.89)).frame(width: 260 + Double((row * 97) % 5) * 90, height: 9)
                        }
                    }
                    .padding(48)
                }
                .padding(EdgeInsets(top: bar + 40, leading: 30, bottom: 60, trailing: 30))
            Rectangle().fill(Color.white.opacity(0.45)).frame(height: bar)
            HStack(spacing: 18) {
                ForEach([18.0, 38, 28, 30, 44, 36], id: \.self) { RoundedRectangle(cornerRadius: 3).fill(Color.black.opacity(0.35)).frame(width: $0, height: 7) }
            }
            .padding(.leading, 20).frame(height: bar)
            if let notch = desk.notch {
                UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10, style: .continuous).fill(.black)
                    .frame(width: notch.width, height: notch.height)
                    .offset(x: (desk.size.width - notch.width) * 0.5)
            }
        }
        .frame(width: desk.size.width, height: desk.size.height)
    }
}

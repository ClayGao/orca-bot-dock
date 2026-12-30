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
        "orca-closed", "failed", "stale", "loading", "no-bots", "empty", "chats", "options", "sending", "draft", "refused", "typing", "far-waiting", "far-away", "far-unread"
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
            if !solo { store.bots[1].asks = [Fixtures.ask(words, chat: store.bots[1].chat)] }
        case "hover", "grip": open = nil
        case "waiting":
            open = 1
            store.bots[1].asks = [Fixtures.ask(words, chat: store.bots[1].chat)]
        case "far-waiting":
            open = 1
            Fixtures.far(store, [1, 2])
            store.bots[1].asks = [Fixtures.ask(words, chat: store.bots[1].chat)]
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
            store.bots[2].asks = [Fixtures.ask(words, chat: nil)]
            store.bots[6].asks = [Fixtures.ask(words, chat: nil)]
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
        if let open { dock.present(open, sheet: sheet) }
        if name == "grip" {
            let layout = dock.stage.layout
            dock.pointer(at: layout.toWindow(layout.trayHigh + layout.gripLead, layout.gripLead))
        }
        if name == "hover" { dock.stage(hover: 0) }
        dock.finish()
        return Scene(dock: dock, desk: desk)
    }
}

extension Dock {
    func stage(hover slot: Int) {
        let slotCenter = stage.layout.slots[slot].center
        pointer(at: stage.layout.toWindow(slotCenter, stage.layout.trayDepth / 2))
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

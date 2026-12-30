import Foundation

final class AskingOrca: @unchecked Sendable {
    static let attic = "Attic Mac"
    static let bot = Fixtures.id(1)
    static let chat = Fixtures.id(500)
    static let side = Fixtures.id(502)
    static let uid = Fixtures.id(900)

    struct Item {
        var uid = AskingOrca.uid
        var number = 7
        var event = 60
        var status = "needs_you"
        var chat = AskingOrca.chat
        var askedIn = AskingOrca.chat
        var background = "Some background"
        var questions: [[String: Any]] = [["prompt": "Which seeds?", "options": [["label": "Heirloom", "detail": "You can save them"], ["label": "Hybrid"]], "recommended": 1]]
        var text = "Plain words"
        var owned = false
    }

    private let lock = NSLock()
    private var log: [(host: String, args: [String])] = []
    private var items: [String: [Item]] = ["": [], attic: []]
    private var sendAnswers: [CallResult] = []
    private var state = "idle"
    private var pending: String?
    private var shut: Set<String> = []
    var pageSize = 50
    var showsFail = false

    func put(_ next: [Item], on host: String = "") { lock.withLock { items[host] = next } }
    func edit(on host: String = "", _ change: (inout Item) -> Void) { lock.withLock { change(&items[host]![0]) } }
    func reply(_ results: [CallResult]) { lock.withLock { sendAnswers = results } }
    func set(state next: String) { lock.withLock { state = next } }
    func set(pending kind: String?) { lock.withLock { pending = kind } }
    func shut(_ chat: String) { lock.withLock { _ = shut.insert(chat) } }
    func calls(on host: String = "") -> [[String]] { lock.withLock { log.filter { $0.host == host }.map(\.args) } }
    func sends(on host: String = "") -> [[String]] { calls(on: host).filter { $0.starts(with: ["agent", "send"]) } }
    func shows(on host: String = "") -> [[String]] { calls(on: host).filter { $0.starts(with: ["bot", "item", "show"]) } }

    lazy var runner = FakeOrca { args in self.answer(args) }

    private func row(_ item: Item) -> [String: Any] {
        ["uid": item.uid, "number": item.number, "title": "Seeds", "status": item.status, "chat": ["id": item.chat],
         "question": ["eventId": "e\(item.event)", "text": item.text, "gist": "gist", "decisions": item.questions.map { ["question": $0["prompt"] ?? ""] }]]
    }

    private func events(_ item: Item) -> [[String: Any]] {
        var all: [[String: Any]] = (1..<item.event).map { ["id": "e\($0)", "kind": "commented", "actor": ["kind": "bot"], "data": ["text": "old"]] }
        var data: [String: Any] = ["text": item.text]
        if !item.questions.isEmpty { data["ask"] = ["context": item.background, "questions": item.questions] }
        all.append(["id": "e\(item.event)", "kind": "asked", "actor": ["kind": "bot", "botId": Self.bot, "chatId": item.askedIn], "data": data])
        if item.owned { all.append(["id": "e\(item.event + 1)", "kind": "commented", "actor": ["kind": "owner"], "data": ["answers": "e\(item.event)"]]) }
        return all
    }

    private func answer(_ whole: [String]) -> CallResult {
        var args = whole
        var host = ""
        if let at = args.firstIndex(of: "--environment") {
            host = args[at + 1]
            args.removeSubrange(at...(at + 1))
        }
        return lock.withLock {
            log.append((host, args))
            let here = items[host] ?? []
            switch args.prefix(3).joined(separator: " ") {
            case "bot list --json":
                return .success(["bots": [["id": Self.bot, "name": "Fern"], ["id": Self.bot, "name": "Fern", "server": ["name": Self.attic, "on": Self.attic]]]])
            case "agent list --json":
                return .success(["agents": [["orcaSessionId": Self.chat, "state": state]]])
            case "bot chats --bot":
                return .success(["chats": [Self.chat, Self.side].map { ["id": $0, "title": $0 == Self.side ? "side" : "", "home": $0 == Self.chat, "closed": shut.contains($0)] }])
            case "bot item list":
                return .success(["items": here.map(row)])
            case "bot item show":
                guard !showsFail, let item = here.first(where: { $0.uid == args[3] }) else { return .failure(CallFailure(code: "not_found")) }
                let after = args.firstIndex(of: "--after").flatMap { Int(args[$0 + 1].dropFirst()) } ?? 0
                let rest = events(item).filter { Int(($0["id"] as! String).dropFirst())! > after }
                let page = Array(rest.prefix(pageSize))
                return .success(["item": row(item), "events": page, "nextCursor": rest.count > page.count ? page.last!["id"]! : NSNull()])
            default:
                if args[1] == "send" { return sendAnswers.isEmpty ? .success(["status": "accepted"]) : sendAnswers.removeFirst() }
                if args[1] == "read" {
                    return .success(["state": state == "working" ? "working" : "idle", "entries": pending.map { [["kind": $0, "pending": true, "text": "May I?"]] } ?? []])
                }
                return .success([:])
            }
        }
    }
}

@MainActor
func answerTests() async {
    let words = Words(chinese: false)
    let near = AskingOrca.bot
    let far = AskingOrca.bot + "@" + AskingOrca.attic
    let quick = Duration.milliseconds(240)

    func key(_ event: Int = 60, on host: String? = nil, uid: String = AskingOrca.uid) -> AskKey { AskKey(uid: uid, event: "e\(event)", on: host) }

    func ready(_ orca: AskingOrca, open: String = near, hold: Duration = quick) async -> (Store, Question) {
        let store = Store(runner: orca.runner, words: words, hold: hold)
        store.tapGuard = 0
        store.start()
        _ = await Check.until { store.bots.count == 2 && store.bots.allSatisfy { $0.chat != nil } && store.bot(open)?.asks.isEmpty == false }
        store.opened(open)
        let ask = store.bot(open).flatMap(store.ask)
        _ = await Check.until { ask?.key.flatMap { store.inquiries[$0]?.question } != nil }
        let question = ask?.key.flatMap { store.inquiries[$0]?.question }
        Check.that(question != nil, "the question is read")
        return (store, question ?? Question(key: key(), number: 0))
    }

    func text(_ send: [String]) -> String { String(send.first { $0.hasPrefix("--text=") }?.dropFirst(7) ?? "") }

    await Check.test("a run without a window can read but never send or open") {
        let mark = NSTemporaryDirectory() + UUID().uuidString
        let runner = OrcaRunner(path: fakeCLI("echo \"$2\" >> '\(mark)'\necho '{\"ok\":true,\"result\":{}}'"), onlyReads: true)
        for command in [try Commands.send(chat: ChatRef(chatID), text: "hi"), try Commands.send(chat: ChatRef(chatID, on: "Attic"), text: "hi"), try Commands.open(chat: ChatRef(chatID), bot: "Fern")] {
            guard case .failure(let failure) = await runner.run(command) else { Check.that(false, "\(command.args) ran"); continue }
            Check.that(failure.code == "only_reads", failure.code)
        }
        Check.that(!FileManager.default.fileExists(atPath: mark), "orca was not even started")
        guard case .success = await runner.run(try Commands.item(AskingOrca.uid)) else { return Check.that(false, "reads still work") }
    }

    await Check.test("reading one item is an allowed command with checked parts") {
        let uid = AskingOrca.uid
        Check.that(try Commands.item(uid, after: "e41", on: "Attic Mac").args == ["bot", "item", "show", uid, "--after", "e41", "--environment", "Attic Mac", "--json"], "args")
        for command in [try Commands.item(uid), try Commands.item(uid, after: "e41"), try Commands.item(uid, on: "Attic Mac")] {
            Check.that(Commands.isAllowed(command.args) && Commands.onlyReads(command.args), "\(command.args)")
        }
        for (uid, event) in [("27", nil), (uid, "27"), (uid, "--x"), (uid, "e1 ")] as [(String, String?)] { Check.that((try? Commands.item(uid, after: event)) == nil, "\(uid) \(event ?? "")") }
        for args in [["bot", "item", "done", uid, "--json"], ["bot", "item", "comment", uid, "--json"]] { Check.that(!Commands.isAllowed(args), "\(args)") }
    }

    await Check.test("a question is read whole: background, prompt, options, star, several, multi") {
        let long = String(repeating: "A long paragraph with **marks**.\n\n", count: 900).trimmingCharacters(in: .whitespacesAndNewlines)
        let orca = AskingOrca()
        orca.put([.init(background: long + "\n@\"/Users/x/a.png\"", questions: [["prompt": "One\nmore line", "options": [["label": "甲，照這版送", "detail": "d"], ["label": "B"]], "recommended": 0], ["prompt": "Two", "options": [["label": "x"], ["label": "y"]], "multi": true], ["prompt": "Three", "options": [[String: Any]]()]])])
        let (store, question) = await ready(orca)
        Check.that(question.background == long, "background, \(question.background.count) of \(long.count)")
        Check.that(question.decisions == [
            Decision(prompt: "One\nmore line", options: [Choice(label: "甲，照這版送", detail: "d"), Choice(label: "B")], recommended: 0),
            Decision(prompt: "Two", options: [Choice(label: "x"), Choice(label: "y")], multi: true), Decision(prompt: "Three")
        ], "\(question.decisions)")
        Check.that(orca.shows().allSatisfy { $0.contains("e59") } && orca.shows().count == 1, "reads from the question on, once: \(orca.shows())")
        store.quit()
    }

    await Check.test("odd questions show, but are not answered here") {
        let cases: [(AskingOrca.Item, Obstacle)] = [
            (.init(questions: []), .prose),
            (.init(questions: [["prompt": "q\u{202e}", "options": [["label": "a"]]]]), .unusual),
            (.init(questions: [["prompt": "q", "options": [["label": "a\u{200b}"]]]]), .unusual),
            (.init(questions: [["prompt": "q", "options": (0..<13).map { ["label": "\($0)"] }]]), .unusual),
            (.init(askedIn: AskingOrca.side), .moved),
            (.init(askedIn: ""), .noChat)
        ]
        for (item, obstacle) in cases {
            let orca = AskingOrca()
            orca.put([item])
            let (store, question) = await ready(orca)
            Check.that(store.obstacle(question) == obstacle, "\(obstacle) gave \(String(describing: store.obstacle(question)))")
            store.choose(0, at: 0, in: question)
            Check.that(store.replies.isEmpty && store.answers.press(question, [Pick(options: [0])]) == nil, "\(obstacle) can't be pressed")
            store.quit()
        }
        let orca = AskingOrca()
        orca.put([.init(chat: AskingOrca.side, askedIn: AskingOrca.side)])
        orca.shut(AskingOrca.side)
        let (store, question) = await ready(orca)
        Check.that(store.obstacle(question) == .closed && !store.canAnswer(question), "a closed chat")
        store.quit()
    }

    await Check.test("an option goes out word for word, after the wait, to the chat that asked") {
        let orca = AskingOrca()
        let label = "合這一版，  $(x) `y` \"z\" 'q' -- 不要改"
        orca.put([.init(questions: [["prompt": "Merge  it\nnow?", "options": [["label": label], ["label": "No"]]]])])
        let (store, question) = await ready(orca)
        store.choose(0, at: 0, in: question)
        Check.that(store.replies[question.key]?.state == .holding(3), "\(String(describing: store.replies[question.key]?.state))")
        Check.that(store.bot(near)?.sending == true, "the tile says so")
        try await Task.sleep(for: .milliseconds(120))
        Check.that(orca.sends().isEmpty, "nothing yet")
        Check.that(await Check.until { store.replies[question.key]?.state == .sent(queued: false) }, "sent")
        Check.that(orca.sends().count == 1 && text(orca.sends()[0]) == label + "\n(Answer to item #7, question: Merge it now?)", "\(orca.sends())")
        Check.that(orca.sends()[0].contains("orca_session_id:" + AskingOrca.chat) && orca.sends(on: AskingOrca.attic).isEmpty, "the right chat")
        let order = orca.calls().map { $0.prefix(3).joined(separator: " ") }
        Check.that(orca.shows().count == 2 && order.lastIndex(of: "bot item show")! < order.firstIndex { $0.hasPrefix("agent send") }!, "read again right before")
        Check.that(store.bot(near)?.state == .quiet && store.waiting == 0 && store.bot(near)?.sending == false, "no longer waits for you")
        store.quit()
    }

    await Check.test("cancel within the wait sends nothing, and the answer can be given again") {
        let orca = AskingOrca()
        orca.put([.init()])
        let (store, question) = await ready(orca)
        store.choose(0, at: 0, in: question)
        try await Task.sleep(for: .milliseconds(100))
        store.cancelAnswer(question.key)
        Check.that(store.replies.isEmpty && store.bot(near)?.sending == false, "back to the options")
        try await Task.sleep(for: .milliseconds(350))
        Check.that(orca.sends().isEmpty, "\(orca.sends())")
        store.choose(1, at: 0, in: question)
        try await Task.sleep(for: .milliseconds(20))
        store.cancelAnswer(question.key)
        store.choose(0, at: 0, in: question)
        Check.that(await Check.until { store.replies[question.key]?.state == .sent(queued: false) }, "sent")
        try await Task.sleep(for: .milliseconds(300))
        Check.that(orca.sends().count == 1 && text(orca.sends()[0]).hasPrefix("Heirloom\n"), "only the last press, once: \(orca.sends())")
        store.quit()
    }

    await Check.test("many presses send once") {
        let orca = AskingOrca()
        orca.put([.init()])
        let (store, question) = await ready(orca)
        for n in 0..<12 {
            store.choose(n % 2, at: 0, in: question)
            store.answers.press(question, [Pick(options: [n % 2])])
        }
        _ = await Check.until { store.replies[question.key]?.state == .sent(queued: false) }
        store.choose(1, at: 0, in: question)
        store.answers.press(question, [Pick(options: [1])])
        try await Task.sleep(for: .milliseconds(400))
        Check.that(orca.sends().count == 1 && text(orca.sends().first ?? []).hasPrefix("Heirloom"), "\(orca.sends())")
        store.quit()
    }

    await Check.test("a question that changed or was answered during the wait is not sent") {
        let orca = AskingOrca()
        orca.put([.init()])
        let (store, question) = await ready(orca)
        store.choose(0, at: 0, in: question)
        orca.edit { $0.event = 64; $0.questions = [["prompt": "Which pot?", "options": [["label": "Stone"], ["label": "Tin"]]]] }
        Check.that(await Check.until { store.inquiries[key(64)]?.question != nil }, "the new one is read")
        try await Task.sleep(for: .milliseconds(100))
        Check.that(orca.sends().isEmpty && store.replies.isEmpty, "not sent")
        Check.that(store.bot(near).flatMap(store.ask)?.key == key(64) && store.inquiries[key(64)]?.fresh == true, "and shown as new")
        Check.that(store.bot(near)?.asks.count == 1, "in place of the old one")

        orca.edit { $0.questions = [["prompt": "Which pot?", "options": [["label": "Tin"], ["label": "Stone"]]]] }
        store.choose(0, at: 0, in: store.inquiries[key(64)]!.question!)
        Check.that(await Check.until { store.inquiries[key(64)]?.question?.decisions[0].options[0].label == "Tin" }, "other options under the same number")
        try await Task.sleep(for: .milliseconds(100))
        Check.that(orca.sends().isEmpty && store.replies.isEmpty, "not sent either")

        for how in ["owner", "closed"] {
            orca.put([.init()])
            let (store, question) = await ready(orca)
            store.choose(0, at: 0, in: question)
            orca.edit { if how == "owner" { $0.owned = true } else { $0.status = "in_progress" } }
            Check.that(await Check.until { store.replies[question.key]?.state == .late }, "\(how): \(String(describing: store.replies[question.key]?.state))")
            Check.that(orca.sends().isEmpty, "\(how) not sent")
            store.dismissAnswer(question.key)
            Check.that(store.bot(near)?.asks.isEmpty == true, "\(how) leaves")
            store.quit()
        }
        store.quit()
    }

    await Check.test("a list that is read during the wait does not lose or free the answer") {
        let orca = AskingOrca()
        orca.put([.init()])
        let (store, question) = await ready(orca, hold: .milliseconds(600))
        store.choose(0, at: 0, in: question)
        orca.put([])
        store.refreshAll()
        try await Task.sleep(for: .milliseconds(250))
        Check.that(store.bot(near)?.asks.count == 1 && store.bot(near)?.sending == true, "still there to cancel")
        store.cancelAnswer(question.key)
        store.refreshAll()
        Check.that(await Check.until { store.bot(near)?.asks.isEmpty == true }, "then it goes")
        Check.that(orca.sends().isEmpty, "nothing sent")
        store.quit()
    }

    await Check.test("an unclear result says so and repeats with the same number, a clear failure can start over") {
        let orca = AskingOrca()
        orca.put([.init()])
        orca.reply([.failure(CallFailure(code: "runtime_timeout", requestID: requestID, mayHaveRun: true)), .failure(CallFailure(code: "runtime_timeout", mayHaveRun: true))])
        let (store, question) = await ready(orca)
        store.choose(0, at: 0, in: question)
        Check.that(await Check.until { store.replies[question.key]?.state == .unsure(canRetry: true) }, "unsure")
        store.choose(1, at: 0, in: question)
        Check.that(orca.sends().count == 1, "no other answer meanwhile")
        for expected in [ReplyState.unsure(canRetry: true), .sent(queued: false)] {
            for _ in 0..<4 { store.retryAnswer(question.key) }
            Check.that(await Check.until { store.replies[question.key]?.going == false }, "settles")
            Check.that(store.replies[question.key]?.state == expected, "\(expected) gave \(String(describing: store.replies[question.key]?.state))")
        }
        let sends = orca.sends()
        Check.that(sends.count == 3 && sends[1...].allSatisfy { $0.contains("--retry-request") && $0.contains(requestID) && text($0) == text(sends[0]) }, "\(sends)")
        store.quit()

        let blind = AskingOrca()
        blind.put([.init()])
        blind.reply([.failure(CallFailure(code: "timeout", mayHaveRun: true))])
        let (second, lost) = await ready(blind)
        second.choose(0, at: 0, in: lost)
        Check.that(await Check.until { second.replies[lost.key]?.state == .unsure(canRetry: false) }, "unsure for good")
        second.retryAnswer(lost.key)
        second.choose(0, at: 0, in: lost)
        try await Task.sleep(for: .milliseconds(350))
        Check.that(blind.sends().count == 1, "never sent blindly")
        second.quit()

        let down = AskingOrca()
        down.put([.init()])
        down.reply([.failure(CallFailure(code: "runtime_unavailable"))])
        let (third, failed) = await ready(down)
        third.choose(0, at: 0, in: failed)
        Check.that(await Check.until { third.replies[failed.key]?.state == .failed("runtime_unavailable") }, "failed")
        Check.that(third.picks(for: failed)[0].options == [0] && third.waiting > 0, "the pick stays, it still waits")
        third.choose(0, at: 0, in: failed)
        Check.that(await Check.until { third.replies[failed.key]?.state == .sent(queued: false) }, "again")
        down.showsFail = true
        third.quit()

        let unread = AskingOrca()
        unread.put([.init()])
        let (fourth, blank) = await ready(unread)
        unread.showsFail = true
        fourth.choose(0, at: 0, in: blank)
        Check.that(await Check.until { if case .failed = fourth.replies[blank.key]?.state { true } else { false } } && unread.sends().isEmpty, "no send without a fresh read")
        fourth.quit()
    }

    await Check.test("several decisions and several picks go out as one message") {
        let orca = AskingOrca()
        orca.put([.init(questions: [["prompt": "One", "options": [["label": "a"], ["label": "b"]]], ["prompt": "Two", "options": [["label": "x"], ["label": "y"], ["label": "z"]], "multi": true], ["prompt": "Three", "options": [[String: Any]]()]])])
        let (store, question) = await ready(orca)
        store.choose(1, at: 0, in: question)
        store.choose(2, at: 1, in: question)
        store.choose(1, at: 1, in: question)
        store.choose(0, at: 1, in: question)
        store.choose(1, at: 1, in: question)
        store.typeOther(true, at: 1, in: question)
        store.write(" and w ", at: 1, in: question)
        store.submit(question)
        Check.that(store.replies.isEmpty && !store.isReady(question), "not before all are answered")
        store.write("free\nwords", at: 2, in: question)
        store.submit(question)
        Check.that(await Check.until { store.replies[question.key]?.state == .sent(queued: false) }, "sent")
        Check.that(text(orca.sends().first ?? []) == "b\n(Answer to item #7, question 1 of 3: One)\n\nx, z, and w\n(Answer to item #7, question 2 of 3: Two)\n\nfree\nwords\n(Answer to item #7, question 3 of 3: Three)", text(orca.sends().first ?? []))
        store.quit()
    }

    await Check.test("own words replace an option, and commands or hidden characters never leave") {
        let orca = AskingOrca()
        orca.put([.init()])
        let (store, question) = await ready(orca)
        store.typeOther(true, at: 0, in: question)
        for bad in ["", "  ", "/compact", "a\u{202e}b", String(repeating: "x", count: 2001)] {
            store.write(bad, at: 0, in: question)
            store.submit(question)
            Check.that(store.replies.isEmpty, bad.prefix(12).debugDescription)
        }
        store.write("Neither, wait for rain", at: 0, in: question)
        store.submit(question)
        Check.that(await Check.until { store.replies[question.key]?.state == .sent(queued: false) }, "sent")
        Check.that(text(orca.sends()[0]).hasPrefix("Neither, wait for rain\n(Answer"), "\(orca.sends())")
        store.quit()
        let slash = AskingOrca()
        slash.put([.init(questions: [["prompt": "q", "options": [["label": "/clear"]]]])])
        let (other, asked) = await ready(slash)
        other.choose(0, at: 0, in: asked)
        Check.that(other.replies.isEmpty, "an option can't be a command")
        other.quit()
    }

    await Check.test("the same item on two computers stays apart") {
        let orca = AskingOrca()
        orca.put([.init()])
        orca.put([.init(questions: [["prompt": "There?", "options": [["label": "Yes there"]]]])], on: AskingOrca.attic)
        let (store, question) = await ready(orca, open: far)
        Check.that(question.key.host == AskingOrca.attic && question.decisions[0].prompt == "There?", "\(question.key)")
        store.choose(0, at: 0, in: question)
        Check.that(store.bot(near)?.sending == false && store.bot(far)?.sending == true, "only that bot")
        Check.that(await Check.until { store.replies[question.key]?.state == .sent(queued: false) }, "sent")
        Check.that(orca.sends(on: AskingOrca.attic).count == 1 && orca.sends().isEmpty, "there, not here")
        Check.that(store.bot(near)?.state == .waiting && store.bot(far)?.state == .quiet, "the local one still waits")
        Check.that(store.replies[key()] == nil && store.inquiries[key()] == nil, "nothing under the local key")
        store.quit()
    }

    await Check.test("closing, switching and hiding do not cancel, and opening again can") {
        let orca = AskingOrca()
        orca.put([.init()])
        let (store, question) = await ready(orca, hold: .milliseconds(600))
        let dock = Dock(store: store, placement: .right, surroundings: Surroundings(screen: CGSize(width: 1440, height: 900)))
        dock.present(0)
        store.choose(0, at: 0, in: question)
        dock.close()
        dock.present(1)
        dock.setVisible(false)
        Check.that(store.bot(near)?.sending == true, "still going")
        dock.setVisible(true)
        dock.present(0)
        store.cancelAnswer(question.key)
        try await Task.sleep(for: .milliseconds(700))
        Check.that(orca.sends().isEmpty, "cancelled after coming back")
        store.choose(0, at: 0, in: question)
        dock.setVisible(false)
        Check.that(await Check.until { store.replies[question.key]?.state == .sent(queued: false) } && orca.sends().count == 1, "goes out while hidden")
        store.quit()
    }

    await Check.test("the end of the program during the wait sends nothing, then or later") {
        let orca = AskingOrca()
        orca.put([.init()])
        let (store, question) = await ready(orca)
        store.choose(0, at: 0, in: question)
        store.quit()
        try await Task.sleep(for: .milliseconds(400))
        let (next, again) = await ready(orca)
        try await Task.sleep(for: .milliseconds(400))
        Check.that(orca.sends().isEmpty, "\(orca.sends())")
        Check.that(next.canAnswer(again) && next.replies.isEmpty, "the question is open again")
        next.quit()
    }

    await Check.test("a question or a permission in the middle of a turn has no way to answer here") {
        for kind in ["question", "approval"] {
            let orca = AskingOrca()
            orca.put([.init()])
            let (store, question) = await ready(orca)
            orca.set(pending: kind)
            store.opened(nil)
            store.opened(near)
            Check.that(await Check.until { store.bot(near).flatMap(store.ask)?.kind == (kind == "approval" ? .approval : .question) }, kind)
            let ask = store.bot(near).flatMap(store.ask)
            Check.that(ask?.key == nil && ask?.text == "May I?", "\(kind) has nothing to answer with")
            store.answers.press(question, [Pick(options: [0])])
            Check.that(await Check.until { store.replies[question.key]?.state == .failed("asking") }, "\(kind): nothing is sent into it")
            Check.that(orca.sends().isEmpty, kind)
            store.quit()
        }
    }

    await Check.test("a busy bot gets the answer queued, and the screen says so") {
        let orca = AskingOrca()
        orca.put([.init()])
        orca.set(state: "working")
        let (store, question) = await ready(orca)
        store.choose(0, at: 0, in: question)
        Check.that(await Check.until { store.replies[question.key]?.state == .sent(queued: true) }, "\(String(describing: store.replies[question.key]?.state))")
        store.quit()
    }

    await Check.test("several questions of one bot are counted and turned one by one") {
        let orca = AskingOrca()
        let second = Fixtures.id(901)
        orca.put([.init(chat: AskingOrca.side, askedIn: AskingOrca.side), .init(uid: second, number: 8, questions: [["prompt": "Second", "options": [["label": "ok"]]]])])
        let (store, _) = await ready(orca)
        let bot = { store.bot(near)! }
        Check.that(store.asks(for: bot()).count == 2 && store.ask(for: bot())?.key == key(uid: second), "starts with the one of the chat on screen")
        store.turn(1, for: near)
        Check.that(store.ask(for: bot())?.key == key(uid: second), "no further")
        store.turn(-1, for: near)
        Check.that(store.ask(for: bot())?.key == key(), "back one")
        Check.that(await Check.until { store.inquiries[key()]?.question != nil }, "read when shown")
        store.choose(0, at: 0, in: store.inquiries[key()]!.question!)
        Check.that(await Check.until { store.replies[key()]?.state == .sent(queued: false) }, "sent")
        Check.that(orca.sends()[0].contains("orca_session_id:" + AskingOrca.side), "to its own chat")
        Check.that(store.waiting == 1 && store.bot(near)?.state == .waiting, "one left")
        store.quit()
    }

    await Check.test("questions are read when opened or changed, not every round") {
        let orca = AskingOrca()
        orca.put([.init()])
        let store = Store(runner: orca.runner, words: words)
        store.start()
        _ = await Check.until { store.bots.count == 2 && store.bots.contains { !$0.asks.isEmpty } }
        store.refreshAll()
        try await Task.sleep(for: .milliseconds(200))
        Check.that(orca.shows().isEmpty, "closed: none")
        store.opened(near)
        _ = await Check.until { store.inquiries[key()]?.question != nil }
        for _ in 0..<6 {
            store.refreshAll()
            try await Task.sleep(for: .milliseconds(60))
        }
        Check.that(orca.shows().count == 1, "open: once, not \(orca.shows().count)")
        orca.edit { $0.event = 70 }
        store.refreshAll()
        Check.that(await Check.until { orca.shows().count == 2 }, "again when it changes")
        store.quit()
    }

    await Check.test("a question after many events, or on a later page, is still found") {
        let orca = AskingOrca()
        orca.pageSize = 1
        orca.put([.init(owned: false)])
        let (store, _) = await ready(orca)
        orca.edit { $0.owned = true }
        guard case .success(.answered) = await store.answers.read(key()) else { return Check.that(false, "the answer on the next page counts") }
        store.quit()
    }

    await Check.test("a second press right after the card changed is ignored") {
        let orca = AskingOrca()
        orca.put([.init()])
        let (store, question) = await ready(orca)
        store.tapGuard = 0.2
        store.moved()
        store.choose(0, at: 0, in: question)
        Check.that(store.replies.isEmpty, "too soon")
        try await Task.sleep(for: .milliseconds(220))
        store.choose(0, at: 0, in: question)
        store.cancelAnswer(question.key)
        Check.that(store.replies[question.key]?.going == true, "a double click does not cancel")
        store.quit()
    }

    await Check.test("links to a bot are built from checked parts and only leave for another computer") {
        Check.that(Links.bot(near)?.absoluteString == "orca://bot/\(near)" && Links.bot(near, item: 7)?.absoluteString == "orca://bot/\(near)?botItem=7", "form")
        for (id, item) in [(far, nil), ("x/../y", nil), (near, 0), (near, -1), (near, 10_000_000_000)] as [(String, Int?)] { Check.that(Links.bot(id, item: item) == nil, "\(id) \(item ?? -9)") }
        let orca = AskingOrca()
        orca.put([.init()], on: AskingOrca.attic)
        orca.put([.init()])
        let (store, _) = await ready(orca, open: far)
        var links: [String] = []
        store.onOpenLink = { links.append($0.absoluteString) }
        store.openInOrca(far)
        Check.that(links == ["orca://bot/\(near)?botItem=7"], "\(links)")
        store.openInOrca(near)
        Check.that(await Check.until { orca.calls().contains { $0.contains("open") } } && links.count == 1, "a local one uses the command")
        Check.that(!orca.calls(on: AskingOrca.attic).contains { $0.contains("open") }, "nothing opens on the other screen")
        store.quit()
    }
}

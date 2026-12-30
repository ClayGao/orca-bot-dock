import Foundation

final class PairedOrca: @unchecked Sendable {
    static let attic = "Attic Mac"
    static let twin = Fixtures.id(1)
    static let twinChat = Fixtures.id(500)
    static let far = Fixtures.id(2)
    static let farChat = Fixtures.id(501)

    private let lock = NSLock()
    private var log: [(host: String, args: [String])] = []
    private var isDown = false
    private var states = ["": "idle", attic: "idle"]
    private var isAsking = false
    private var isPaired = true

    var down: Bool { get { lock.withLock { isDown } } set { lock.withLock { isDown = newValue } } }
    var asking: Bool { get { lock.withLock { isAsking } } set { lock.withLock { isAsking = newValue } } }
    var paired: Bool { get { lock.withLock { isPaired } } set { lock.withLock { isPaired = newValue } } }
    func set(_ state: String, on host: String) { lock.withLock { states[host] = state } }
    func calls(on host: String) -> [[String]] { lock.withLock { log.filter { $0.host == host }.map(\.args) } }
    func sends(on host: String) -> [[String]] { calls(on: host).filter { $0.starts(with: ["agent", "send"]) } }

    lazy var runner = FakeOrca { args in self.answer(args) }

    private func answer(_ whole: [String]) -> CallResult {
        var args = whole
        var host = ""
        if let at = args.firstIndex(of: "--environment") {
            host = args[at + 1]
            args.removeSubrange(at...(at + 1))
        }
        lock.withLock { log.append((host, args)) }
        if !host.isEmpty {
            guard host == Self.attic, paired else { return .failure(CallFailure(code: "invalid_argument")) }
            if down { return .failure(CallFailure(code: "remote_runtime_unavailable")) }
        }
        let names = host.isEmpty ? ["Twin": Self.twin] : ["Twin": Self.twin, "Far": Self.far]
        let chats = host.isEmpty ? ["Twin": Self.twinChat] : ["Twin": Self.twinChat, "Far": Self.farChat]
        func known(_ name: String) -> Bool { names[name] != nil }
        let place = host.isEmpty ? "here" : "attic"
        switch args.prefix(3).joined(separator: " ") {
        case "bot list --json":
            var rows: [[String: Any]] = [["id": Self.twin, "name": "Twin"]]
            if paired, !down {
                rows += [["id": Self.twin, "name": "Twin"], ["id": Self.far, "name": "Far"]].map { $0.merging(["server": ["name": Self.attic, "on": Self.attic]]) { a, _ in a } }
            }
            return .success(["bots": rows, "unreachable": paired && down ? [["name": Self.attic]] : []])
        case "agent list --json":
            let state = lock.withLock { states[host] ?? "idle" }
            return .success(["agents": chats.values.map { ["orcaSessionId": $0, "state": state] }])
        case "bot chats --bot":
            guard let chat = chats[args[3]] else { return .failure(CallFailure(code: "invalid_argument")) }
            return .success(["chats": [["id": chat, "title": place, "home": true]]])
        case "bot item list":
            guard known(args[4]) else { return .failure(CallFailure(code: "invalid_argument")) }
            return .success(["items": asking && args[4] == "Far" ? [["status": "needs_you", "title": "t", "question": ["text": "Which one?"]]] : []])
        default:
            if args[1] == "send" { return .success(["status": "accepted"]) }
            guard chats.values.contains(where: { args[2] == "orca_session_id:\($0)" }) else { return .failure(CallFailure(code: "not_found")) }
            return .success(["state": "idle", "entries": [["kind": "message", "role": "assistant", "text": place]]])
        }
    }
}

@MainActor
func remoteTests() async {
    let words = Words(chinese: false)

    await Check.test("a bot on a paired computer fills like any other") {
        let orca = PairedOrca()
        let store = Store(runner: orca.runner, words: words)
        store.start()
        Check.that(await Check.until(1.5) { store.bots.count == 3 && store.bots.allSatisfy { $0.chat != nil } }, "\(store.bots.map { "\($0.name): \($0.chats.count) chats" })")
        store.stop()
    }

    let attic = PairedOrca.attic
    let near = PairedOrca.twin
    let far = PairedOrca.twin + "@" + attic
    let other = PairedOrca.far + "@" + attic

    func filled(_ orca: PairedOrca) async -> Store {
        let store = Store(runner: orca.runner, words: words)
        store.start()
        let full = await Check.until { store.bots.count == 3 && store.bots.allSatisfy { $0.chat != nil } }
        Check.that(full, "filled")
        return store
    }

    await Check.test("the computer is one checked argument, and only where it belongs") {
        let id = Fixtures.id(9)
        let chat = ChatRef(id, on: "Attic $(x) Mac")
        let tail = ["--environment", "Attic $(x) Mac", "--json"]
        Check.that(try Commands.agents(on: chat.host).args == ["agent", "list"] + tail, "agents")
        Check.that(try Commands.chats(bot: "Far", on: chat.host).args == ["bot", "chats", "--bot", "Far"] + tail, "chats")
        Check.that(try Commands.items(bot: "Far", on: chat.host).args == ["bot", "item", "list", "--bot", "Far", "--limit", "100"] + tail, "items")
        Check.that(try Commands.read(chat: chat).args == ["agent", "read", "orca_session_id:\(id)", "--limit", "100"] + tail, "read")
        Check.that(try Commands.send(chat: chat, text: "hi", retry: requestID).args == ["agent", "send", "--id", "orca_session_id:\(id)", "--text=hi", "--retry-request", requestID] + tail, "send")
        for command in [try Commands.agents(on: chat.host), try Commands.chats(bot: "Far", on: chat.host), try Commands.items(bot: "Far", on: chat.host), try Commands.read(chat: chat), try Commands.send(chat: chat, text: "hi"), try Commands.send(chat: chat, text: "hi", retry: requestID)] {
            Check.that(Commands.isAllowed(command.args), "\(command.args)")
        }
        for bad in ["", "-x", "--json", "local", "LOCAL", " Attic", "Attic ", "a\nb", "a\u{202e}b", String(repeating: "x", count: 101)] {
            Check.that((try? Commands.send(chat: ChatRef(id, on: bad), text: "hi")) == nil && (try? Commands.agents(on: bad)) == nil, "refuses \(bad.debugDescription)")
            Check.that(!Commands.isAllowed(["agent", "send", "--id", "orca_session_id:\(id)", "--text=hi", "--environment", bad, "--json"]), "never runs \(bad.debugDescription)")
        }
        Check.that((try? Commands.open(chat: chat, bot: "Far")) == nil, "nothing opens there")
        for args in [["bot", "list"], ["plugin", "list"], ["bot", "chats", "open", "orca_session_id:\(id)", "--bot", "Far", "--focus"]] {
            Check.that(!Commands.isAllowed(args + tail), "\(args)")
        }
    }

    await Check.test("a bot whose computer can't be understood is left out, never taken for a local one") {
        let odd: [Any] = ["Attic", ["name": "Attic"], ["on": "local", "name": "x"], ["on": "-x"], 3]
        for server in odd {
            Check.that(Records.bots(["bots": [["id": near, "name": "Twin", "server": server]]]).isEmpty, "\(server)")
        }
        let rows = Records.bots(["bots": [["id": near, "name": "Twin"], ["id": near, "name": "Twin", "server": ["on": attic, "name": attic]], ["id": near, "name": "Twin"]]])
        Check.that(rows.map(\.id) == [near, far], "\(rows.map(\.id))")
    }

    await Check.test("twins on two computers keep their own chats, drafts and state") {
        let orca = PairedOrca()
        orca.asking = true
        let store = await filled(orca)
        Check.that(store.bots.map(\.id) == [near, far, other], "\(store.bots.map(\.id))")
        Check.that(store.bot(near)?.record?.title == "here" && store.bot(far)?.record?.title == "attic", "chats")
        for id in [near, far] {
            store.opened(id)
            let chat = store.bot(id)!.chat!
            Check.that(await Check.until { store.readings[chat]?.talk?.lines == [.bot(id == near ? "here" : "attic")] }, "\(id) reads its own chat")
        }
        store.drafts[far] = "only there"
        Check.that(store.drafts[near] == nil, "drafts")
        Check.that(await Check.until { store.bot(other)?.state == .waiting }, "a question there shows")
        Check.that(store.bot(near)?.state == .quiet && store.bot(far)?.state == .quiet, "and only on its bot")
        orca.set("working", on: attic)
        store.refreshAll()
        Check.that(await Check.until { store.bot(far)?.state == .working } && store.bot(near)?.state == .quiet, "work there is not work here")
        orca.set("idle", on: attic)
        orca.set("working", on: "")
        store.refreshAll()
        Check.that(await Check.until { store.bot(far)?.state == .quiet && store.bot(near)?.state == .working }, "nor the other way round")
        store.stop()
    }

    await Check.test("a message goes to the computer its bot lives on, and nowhere else") {
        let orca = PairedOrca()
        let store = await filled(orca)
        for (id, home, away, text) in [(far, attic, "", "to there"), (near, "", attic, "to here")] {
            let (sent, wrong) = (orca.sends(on: home).count, orca.sends(on: away).count)
            store.drafts[id] = text
            let presses = (0..<5).map { _ in store.send(from: id) }
            Check.that(presses == [true, false, false, false, false], "\(presses)")
            Check.that(await Check.until { store.letters.contains { $0.text == text && $0.delivery == .sent(queued: false) } }, "sent")
            Check.that(orca.sends(on: home).count == sent + 1 && orca.sends(on: away).count == wrong, "once, on the right one")
            Check.that(orca.sends(on: home).last?.contains("--text=" + text) == true, "the right words")
        }
        Check.that(store.letters.filter { $0.chat == store.bot(near)?.chat }.map(\.text) == ["to here"], "letters stay apart")
        store.outbox.reconcile(chat: store.bot(near)!.chat!, mine: ["to there", "to here"])
        Check.that(store.letters.map(\.text) == ["to there"], "settling one leaves the other")
        store.drafts[near] = "a"
        store.drafts[far] = "b"
        Check.that(store.send(from: near) && store.send(from: far), "sending to one does not hold up its twin")
        store.stop()
    }

    await Check.test("a retry goes back to the same computer") {
        let turn = NSLock()
        nonisolated(unsafe) var n = 0
        let orca = FakeOrca { args in
            if args[1] == "read" { return quiet(args) }
            return turn.withLock { n += 1; return n } == 1 ? .failure(CallFailure(code: "remote_runtime_unavailable", requestID: requestID, mayHaveRun: true)) : quiet(args)
        }
        let box = Outbox(runner: orca)
        await box.send("hello", to: ChatRef(chatID, on: attic))?.value
        await box.retry(box.letters[0].id)?.value
        Check.that(orca.sends.count == 2 && orca.sends.allSatisfy { Array($0.suffix(3)) == ["--environment", attic, "--json"] } && orca.sends[1].contains(requestID), "\(orca.sends)")
        Check.that(box.send("x", to: ChatRef(chatID, on: "local")) == nil, "a bad computer is refused before it runs")
    }

    await Check.test("a reply lost on the way is unsure, not unsent") {
        for (body, may) in [("{\"code\":\"remote_runtime_unavailable\"}", true), ("{\"code\":\"runtime_timeout\"}", true), ("{\"code\":\"remote_runtime_unavailable\",\"data\":{\"requestSent\":false}}", false), ("{\"code\":\"invalid_argument\"}", false)] {
            guard case .failure(let failure) = OrcaRunner.understand(Data("{\"ok\":false,\"error\":\(body)}".utf8)) else { Check.that(false, body); continue }
            Check.that(failure.mayHaveRun == may, body)
        }
    }

    await Check.test("a computer that is off takes only its own bots, and is not asked over and over") {
        let orca = PairedOrca()
        let store = await filled(orca)
        store.opened(far)
        _ = await Check.until { store.readings[ChatRef(PairedOrca.twinChat, on: attic)]?.talk != nil }
        let tints = store.bots.map(\.tint)
        orca.set("working", on: "")
        orca.down = true
        store.refreshAll()
        Check.that(await Check.until { store.bots.map(\.away) == [false, true, true] }, "\(store.bots.map(\.away))")
        Check.that(await Check.until { store.bot(near)?.state == .working }, "local bots go on")
        Check.that(store.phase == .ready && store.bots.map(\.id) == [near, far, other] && store.bots.map(\.tint) == tints, "all still there, in order")
        Check.that(store.readings[ChatRef(PairedOrca.twinChat, on: attic)]?.talk != nil, "keeps what was read")
        Check.that(store.label(store.bot(far)!) == "Twin, Attic Mac, Can't reach Attic Mac", store.label(store.bot(far)!))
        store.drafts[far] = "wait"
        Check.that(!store.send(from: far) && store.drafts[far] == "wait" && orca.sends(on: attic).isEmpty, "nothing is sent, the draft stays")
        let asked = orca.calls(on: attic).count
        let here = orca.calls(on: "").count
        for _ in 0..<8 {
            store.nudge()
            store.opened(nil)
            store.warm(far)
            store.opened(far)
            try await Task.sleep(for: .milliseconds(150))
        }
        Check.that(orca.calls(on: attic).count == asked, "\(orca.calls(on: attic).count - asked) more calls while it is off")
        Check.that(orca.calls(on: "").count > here, "the local ones are still read")
        orca.down = false
        store.retry(far)
        Check.that(await Check.until { store.bots.allSatisfy { !$0.away } && store.bots.count == 3 }, "comes back")
        Check.that(store.send(from: far), "and takes messages again")
        store.stop()
    }

    await Check.test("waiting between tries grows to five minutes") {
        let waits = (1...7).map { Store.pause(.agents(attic), missed: $0, base: 20) }
        Check.that(waits == [30, 60, 120, 240, 300, 300, 300], "\(waits)")
        let zh = Words(chinese: true)
        Check.that(zh.away("Attic Mac") == "連不到 Attic Mac" && zh.away("閣樓") == "連不到閣樓", "spacing")
        Check.that(Store.pause(.agents(nil), missed: 1, base: 10) == 10, "local as before")
    }

    await Check.test("starting while the other computer is off shows the local bots only") {
        let orca = PairedOrca()
        orca.down = true
        let store = Store(runner: orca.runner, words: words)
        store.start()
        Check.that(await Check.until { store.bots.map(\.id) == [near] && store.bots[0].chat != nil }, "\(store.bots.map(\.id))")
        Check.that(store.phase == .ready && orca.calls(on: attic).isEmpty, "nothing asked there")
        store.stop()
    }

    await Check.test("bots leave with a computer that is no longer paired") {
        let orca = PairedOrca()
        let store = await filled(orca)
        orca.paired = false
        store.refreshAll()
        Check.that(await Check.until { store.bots.map(\.id) == [near] }, "\(store.bots.map(\.id))")
        store.stop()
    }

    await Check.test("opening in Orca runs a command here, and there only follows a link") {
        let orca = PairedOrca()
        let store = await filled(orca)
        var raised = 0
        var links: [URL] = []
        store.onOpenInOrca = { raised += 1 }
        store.onOpenLink = { links.append($0) }
        store.openInOrca(far)
        try await Task.sleep(for: .milliseconds(100))
        Check.that(links.map(\.absoluteString) == ["orca://bot/\(near)"] && !(orca.calls(on: attic) + orca.calls(on: "")).contains { $0.contains("open") }, "no command there")
        store.openInOrca(near)
        Check.that(await Check.until { raised == 2 } && links.count == 1 && orca.calls(on: "").contains { $0.contains("open") }, "here")
        store.stop()
    }
}

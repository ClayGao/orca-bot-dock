import Foundation

let chatID = "3540ecf3-47c3-4876-b825-81bf5d6b3595"
let requestID = "11111111-2222-4333-8444-555555555555"

func fakeCLI(_ body: String) -> String {
    let path = NSTemporaryDirectory() + "fake-orca-\(UUID().uuidString)"
    try! ("#!/bin/bash\n" + body + "\n").write(toFile: path, atomically: true, encoding: .utf8)
    chmod(path, 0o700)
    return path
}

func quiet(_ args: [String]) -> CallResult {
    args[1] == "read" ? .success(["entries": [[String: Any]]()]) : .success(["status": "accepted"])
}

@MainActor
func orcaTests() async {
    await Check.test("a real program gets the text as one argument, without a shell") {
        let log = NSTemporaryDirectory() + UUID().uuidString
        let path = fakeCLI("for a in \"$@\"; do printf '%s\\0' \"$a\"; done > '\(log)'\necho '{\"ok\":true,\"result\":{\"status\":\"accepted\"}}'")
        let text = "$(touch /tmp/x) `id` \"q\" 'q'\n--now ; & 中文"
        let result = await OrcaRunner(path: path).run(try Commands.send(chat: ChatRef(chatID), text: text))
        guard case .success = result else { return Check.that(false, "\(result)") }
        let got = String(decoding: FileManager.default.contents(atPath: log) ?? Data(), as: UTF8.self).components(separatedBy: "\0").dropLast()
        Check.that(Array(got) == ["agent", "send", "--id", "orca_session_id:\(chatID)", "--text=\(text)", "--json"], "\(got)")
    }

    await Check.test("orca gets a short, fixed list of variables") {
        let path = fakeCLI("env | cut -d= -f1 | tr '\\n' ' ' > \"$0.env\"\necho '{\"ok\":true,\"result\":{}}'")
        _ = await OrcaRunner(path: path, inherited: ["HOME": "/tmp", "FAKE_ORCA_X": "1", "SECRET": "2", "LANG": "C"]).run(Commands.bots())
        let seen = Set(try String(contentsOfFile: path + ".env", encoding: .utf8).split(separator: " ").map(String.init))
        Check.that(seen.contains("HOME") && seen.contains("LANG") && !seen.contains("FAKE_ORCA_X") && !seen.contains("SECRET"), "\(seen)")
    }

    await Check.test("a stuck orca is stopped with everything it started") {
        let mark = NSTemporaryDirectory() + UUID().uuidString
        let runner = OrcaRunner(path: fakeCLI("(sleep 30; touch '\(mark)') & echo $! > '\(mark).pid'\nsleep 30"), timeoutScale: 0.08)
        let began = Date()
        let result = await runner.run(Commands.bots())
        guard case .failure(let failure) = result else { return Check.that(false, "should fail") }
        Check.that(failure.code == "timeout" && Date().timeIntervalSince(began) < 4, "\(failure.code) after \(Date().timeIntervalSince(began))")
        try await Task.sleep(for: .milliseconds(100))
        let child = pid_t((try String(contentsOfFile: mark + ".pid", encoding: .utf8)).trimmingCharacters(in: .whitespacesAndNewlines))!
        Check.that(kill(child, 0) != 0, "its child is gone too")
    }

    await Check.test("bad answers become codes") {
        let cases = [("echo nope", "bad_output"), ("exit 3", "bad_output"), ("echo '{\"ok\":false,\"error\":{\"code\":\"runtime_unavailable\",\"data\":{\"requestSent\":false}}}'", "runtime_unavailable"), ("echo '{\"ok\":false,\"error\":{\"code\":\"a b\"}}'", "cli_error")]
        for (body, code) in cases {
            guard case .failure(let failure) = await OrcaRunner(path: fakeCLI(body)).run(Commands.bots()) else { Check.that(false, body); continue }
            Check.that(failure.code == code, "\(body) gave \(failure.code)")
        }
        guard case .failure(let failure) = await OrcaRunner(path: "/nope/orca").run(Commands.bots()) else { return Check.that(false, "missing") }
        Check.that(failure.code == "not_found", failure.code)
    }

    await Check.test("pressing send many times sends once") {
        let orca = FakeOrca { args in
            try? await Task.sleep(for: .milliseconds(30))
            return quiet(args)
        }
        let box = Outbox(runner: orca)
        let tasks = (0..<10).map { _ in box.send("hello", to: ChatRef(chatID)) }
        Check.that(tasks.compactMap { $0 }.count == 1, "one task")
        for task in tasks { await task?.value }
        Check.that(orca.sends.count == 1, "one send")
        Check.that(box.letters.first?.delivery == .sent(queued: false), "sent")
        let id = UUID()
        await box.send("again", to: ChatRef(chatID), id: id)?.value
        await box.send("again", to: ChatRef(chatID), id: id)?.value
        Check.that(orca.sends.count == 2, "the same press is not sent twice")
        Check.that(box.send("/clear", to: ChatRef(chatID)) == nil && box.send("x", to: ChatRef("bad")) == nil, "refused before it runs")
    }

    await Check.test("an unclear answer is repeated with the same request, never sent again") {
        let state = NSLock()
        nonisolated(unsafe) var turn = 0
        let orca = FakeOrca { args in
            if args[1] == "read" { return quiet(args) }
            let n = state.withLock { turn += 1; return turn }
            return n == 1 ? .failure(CallFailure(code: "lost", requestID: requestID, mayHaveRun: true)) : quiet(args)
        }
        let box = Outbox(runner: orca)
        await box.send("hello", to: ChatRef(chatID))?.value
        Check.that(box.letters[0].delivery == .unsure(canRetry: true), "\(box.letters[0].delivery)")
        await box.retry(box.letters[0].id)?.value
        Check.that(orca.sends.count == 2 && orca.sends[1].contains("--retry-request") && orca.sends[1].contains(requestID), "\(orca.sends)")
        let lost = FakeOrca { $0[1] == "read" ? quiet($0) : .failure(CallFailure(code: "timeout", mayHaveRun: true)) }
        let other = Outbox(runner: lost)
        await other.send("hello", to: ChatRef(chatID))?.value
        Check.that(other.letters[0].delivery == .unsure(canRetry: false) && other.retry(other.letters[0].id) == nil && lost.sends.count == 1, "no blind retry")
    }

    await Check.test("nothing is sent while the bot waits for an answer, or when the chat can't be read") {
        let asking = FakeOrca { _ in .success(["entries": [["kind": "question", "pending": true, "text": "?"]]]) }
        let box = Outbox(runner: asking)
        await box.send("hello", to: ChatRef(chatID))?.value
        Check.that(asking.sends.isEmpty && box.letters[0].delivery == .failed("asking"), "asking")
        let broken = FakeOrca { _ in .failure(CallFailure(code: "timeout", mayHaveRun: true)) }
        let other = Outbox(runner: broken)
        await other.send("hello", to: ChatRef(chatID))?.value
        Check.that(broken.sends.isEmpty && other.letters[0].delivery == .failed("timeout"), "unreadable")
    }

    await Check.test("a sent message leaves once it is in the chat") {
        let box = Outbox(runner: FakeOrca { quiet($0) })
        await box.send("ok", to: ChatRef(chatID), seenBefore: 1)?.value
        box.reconcile(chat: ChatRef(chatID), mine: ["ok"])
        Check.that(box.letters.count == 1, "the older one does not count")
        box.reconcile(chat: ChatRef(chatID), mine: ["ok", "ok"])
        Check.that(box.letters.isEmpty, "gone")
    }

    await Check.test("the helper stays only for a plugin that is on") {
        for (status, verdict) in ["idle": LifeVerdict.stay, "running": .stay, "restarting": .stay, "disabled": .leave, "pending": .leave, "errored": .leave, "new-word": .leave] {
            Check.that(Life.judge(.success(["plugins": [["pluginKey": "local.bot-dock", "status": status]]]), key: "local.bot-dock") == verdict, status)
        }
        Check.that(Life.judge(.success(["plugins": [[String: Any]]()]), key: "local.bot-dock") == .leave, "removed")
        Check.that(Life.judge(.failure(CallFailure(code: "runtime_unavailable")), key: "local.bot-dock") == .leave, "no Orca")
    }

    await Check.test("losing the worker keeps the helper while the plugin is on, and ends it after disable") {
        let state = NSLock()
        nonisolated(unsafe) var status = "idle"
        let orca = FakeOrca { _ in .success(["plugins": [["pluginKey": "local.bot-dock", "status": state.withLock { status }]]]) }
        var quits = 0
        let life = Lifeline(runner: orca, key: "local.bot-dock", checks: [0.02], every: 0.03) { quits += 1 }
        life.workerArrived()
        life.workerLeft()
        try await Task.sleep(for: .milliseconds(200))
        Check.that(quits == 0 && orca.calls.count >= 2, "stays, \(orca.calls.count) checks")
        life.workerArrived()
        let seen = orca.calls.count
        state.withLock { status = "disabled" }
        try await Task.sleep(for: .milliseconds(120))
        Check.that(quits == 0 && orca.calls.count <= seen + 1, "no checks while a worker is there")
        life.workerLeft()
        Check.that(await Check.until { quits == 1 }, "quits")
    }

    await Check.test("the end of Orca ends the helper") {
        let orca = Process()
        orca.executableURL = URL(fileURLWithPath: "/bin/sleep")
        orca.arguments = ["30"]
        try orca.run()
        var quits = 0
        let life = Lifeline(runner: NoRunner(), key: "local.bot-dock") { quits += 1 }
        life.follow(pid: orca.processIdentifier)
        try await Task.sleep(for: .milliseconds(100))
        Check.that(quits == 0, "alive")
        kill(orca.processIdentifier, SIGKILL)
        Check.that(await Check.until { quits >= 1 }, "noticed")
        var gone = 0
        let late = Lifeline(runner: NoRunner(), key: "local.bot-dock") { gone += 1 }
        late.follow(pid: orca.processIdentifier)
        Check.that(gone >= 1, "an Orca that is already gone")
    }
}

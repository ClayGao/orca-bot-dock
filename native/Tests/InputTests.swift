import AppKit
import SwiftUI

final class FakeDrag: NSObject, NSDraggingInfo {
    let board: NSPasteboard
    init(_ board: NSPasteboard) { self.board = board }
    var draggingDestinationWindow: NSWindow? { nil }
    var draggingSourceOperationMask: NSDragOperation { .copy }
    var draggingLocation: NSPoint { .zero }
    var draggedImageLocation: NSPoint { .zero }
    var draggedImage: NSImage? { nil }
    var draggingPasteboard: NSPasteboard { board }
    var draggingSource: Any? { nil }
    var draggingSequenceNumber: Int { 1 }
    var draggingFormation: NSDraggingFormation = .none
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }
    func slideDraggedImage(to point: NSPoint) {}
    func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey: Any], using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
    func resetSpringLoading() {}
}

@MainActor
private func ready(_ orca: OrcaRunning, bin: PasteBin = PasteBin()) -> (Store, String, ChatRef) {
    let store = Store(runner: orca, words: Words(chinese: false), bin: bin)
    store.bots = [Bot(id: "b", name: "Gardener", chats: [ChatRecord(id: ChatRef(chatID), title: "", home: true, at: 0)], chat: ChatRef(chatID))]
    store.phase = .ready
    return (store, "b", ChatRef(chatID))
}

private func board(_ fill: (NSPasteboard) -> Void) -> NSPasteboard {
    let board = NSPasteboard(name: NSPasteboard.Name("bot-dock-test-\(UUID().uuidString)"))
    board.clearContents()
    fill(board)
    return board
}

private func png() -> Data {
    let map = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 4, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    return map.representation(using: .png, properties: [:])!
}

@MainActor
func inputTests() async {
    let session = "orca_session_id:\(chatID)"

    await Check.test("file paths are written the way Orca writes them") {
        let cases = [
            "/tmp/a.png": "@/tmp/a.png", "/tmp/筆記.pdf": "@/tmp/筆記.pdf", "/tmp/a b.png": "@\"/tmp/a b.png\"", "/tmp/a\u{202F}b.png": "@\"/tmp/a\u{202F}b.png\"",
            "/tmp/a@2x.png": "@\"/tmp/a@2x.png\"", "/tmp/a \"b\".png": "@'/tmp/a \"b\".png'", "/tmp/a \"b\" 'c'.png": "@\"/tmp/a \\\"b\\\" 'c'.png\""
        ]
        for (path, token) in cases {
            Check.that(Attach.token(path) == token, "\(path) gave \(Attach.token(path))")
            let back = Attach.split(Attach.join("Look at this", [path, "/tmp/z.txt"]))
            Check.that(back.text == "Look at this" && back.paths == [path, "/tmp/z.txt"], "\(path) came back as \(back)")
        }
        Check.that(Attach.join("  ", ["/tmp/a.png"]) == "@/tmp/a.png", "files alone")
        for text in ["mail me@example.com", "ask @pico", "`@/x/y`", "a@/b"] { Check.that(Attach.split(text).text == text && Attach.split(text).paths.isEmpty, "\(text) stays") }
        Check.that(Attach.split("Compare @/a/one.png with @\"/a/two b.png\" now").text == "Compare one.png with two b.png now", "names inside a sentence")
        for bad in ["a.png", "/", "/a\nb", "/a\u{202e}b", "/" + String(repeating: "x", count: 5000)] { Check.that(!Attach.isFine(bad), "refuses \(bad.debugDescription.prefix(20))") }
    }

    await Check.test("only /compact may start with a slash, only for agents that have it, never as a steer") {
        let chat = ChatRef(chatID)
        for text in ["/compact", "/Compact"] {
            Check.that((try? Commands.send(chat: chat, text: text, agent: "claude")).map { Commands.isAllowed($0) } == true, "takes \(text)")
            Check.that((try? Commands.send(chat: chat, text: text)) == nil, "not from an option")
            Check.that((try? Commands.send(chat: chat, text: text, now: true, agent: "claude")) == nil, "not as a steer")
        }
        for text in ["/clear", "/new", "/compact all", "/compact\n@/tmp/a", "/plan", "/x", "/Users/me", "/compact\u{200b}"] {
            Check.that((try? Commands.send(chat: chat, text: text, agent: "claude")) == nil, "refuses \(text)")
        }
        Check.that(!Commands.isAllowed(["agent", "send", "--id", session, "--text=/compact", "--now", "--json"], agent: "claude"), "the last gate too")
        Check.that(!Commands.isAllowed(["agent", "send", "--id", session, "--text=/clear", "--json"], agent: "claude"), "the last gate, clear")
        let orca = FakeOrca { quiet($0) }
        let out = await Wire(runner: orca).deliver("/compact", to: chat, retry: nil)
        Check.that(out.delivery == .failed("refused") && orca.sends.isEmpty, "an answer cannot be a command")
    }

    await Check.test("/compact is only for agents where Orca has the command") {
        let args = ["agent", "send", "--id", session, "--text=/compact", "--json"]
        let retry = Array(args.dropLast()) + ["--retry-request", requestID, "--json"]
        for agent in ["claude", "codex", "opencode"] {
            Check.that(Commands.isAllowed(args, agent: agent) && Commands.isAllowed(retry, agent: agent), "\(agent) at the last gate")
        }
        for agent in ["cursor", "gemini", "qoder-cn", "Claude", "claude ", "", nil] as [String?] {
            Check.that(!Commands.isAllowed(args, agent: agent) && !Commands.isAllowed(retry, agent: agent), "\(agent ?? "nil") at the last gate")
            Check.that((try? Commands.send(chat: ChatRef(chatID), text: "/compact", agent: agent)) == nil, "\(agent ?? "nil") is not even built")
        }
        let other = "orca_session_id:22222222-2222-4222-8222-222222222222"
        let rows: [[String: Any]] = [
            ["orcaSessionId": session, "state": "working", "agent": "claude"], ["orcaSessionId": session, "state": "idle", "agent": "claude"],
            ["orcaSessionId": other, "state": "idle", "agent": "claude"], ["orcaSessionId": other, "state": "working", "agent": "cursor"]
        ]
        let read = Records.agents(["agents": rows], on: nil)
        Check.that(read[ChatRef(chatID)] == AgentRecord(state: .working, agent: "claude"), "\(read)")
        Check.that(read[ChatRef("22222222-2222-4222-8222-222222222222")] == AgentRecord(state: .working), "two agents for one chat is unknown")
        for value in [NSNull(), 7] as [Any] { Check.that(Records.agents(["agents": [["orcaSessionId": session, "agent": value]]], on: nil)[ChatRef(chatID)] == AgentRecord(), "no name") }
    }

    await Check.test("the runner lets /compact through with its agent") {
        let log = NSTemporaryDirectory() + UUID().uuidString
        let path = fakeCLI("for a in \"$@\"; do printf '%s\\0' \"$a\"; done > '\(log)'\necho '{\"ok\":true,\"result\":{\"status\":\"accepted\"}}'")
        let result = await OrcaRunner(path: path).run(try Commands.send(chat: ChatRef(chatID), text: "/compact", agent: "claude"))
        let got = (try? String(contentsOfFile: log, encoding: .utf8))?.split(separator: "\0").map(String.init) ?? []
        Check.that(got == ["agent", "send", "--id", session, "--text=/compact", "--json"], "\(got) \(result)")
    }

    await Check.test("/compact is sent for Claude, and nothing is sent for others or before the list is read") {
        func orca(_ listed: String?, reads: String?) -> FakeOrca {
            FakeOrca { args in
                switch args.prefix(2).joined(separator: " ") {
                case "bot list": return .success(["bots": [["id": Fixtures.id(1), "name": "Gardener"]]])
                case "agent list": return .success(["agents": [["orcaSessionId": session, "state": "idle"].merging(listed.map { ["agent": $0] } ?? [:]) { $1 }]])
                case "bot chats": return .success(["chats": [["id": chatID, "title": "", "home": true]]])
                case "bot item": return .success(["items": [[String: Any]]()])
                case "agent read": return .success((reads.map { ["agent": $0] } ?? [:] as [String: Any]).merging(["entries": [[String: Any]]()]) { $1 })
                default: return quiet(args)
                }
            }
        }
        for (listed, fine) in [("claude", true), ("cursor", false), (nil, false)] as [(String?, Bool)] {
            let fake = orca(listed, reads: listed)
            let store = Store(runner: fake, words: Words(chinese: false))
            store.start()
            _ = await Check.until { store.bots.first?.chat != nil && store.agents[ChatRef(chatID)] != nil }
            let id = store.bots[0].id
            store.drafts[id] = "/compact"
            Check.that(store.canSend(from: id) == fine && (store.problem(for: id) == nil) == fine, "\(listed ?? "nil")")
            Check.that(fine || store.problem(for: id) == "Use /compact in Orca for this bot.", "says where")
            Check.that(store.send(from: id) == fine, "Enter")
            if fine { _ = await Check.until { store.letters.first?.delivery == .sent(queued: false) } }
            Check.that(fake.sends == (fine ? [["agent", "send", "--id", session, "--text=/compact", "--json"]] : []), "\(fake.sends)")
            Check.that(fine || store.drafts[id] == "/compact", "the draft stays")
            store.stop()
        }
        let (store, id, _) = ready(orca("claude", reads: "claude"))
        store.drafts[id] = "/compact"
        Check.that(!store.canSend(from: id) && !store.send(from: id), "no list yet")
    }

    await Check.test("/compact is refused when the chat's agent changed after it was typed") {
        for reads in ["cursor", "codex", nil] as [String?] {
            let fake = FakeOrca { $0[1] == "read" ? .success((reads.map { ["agent": $0] } ?? [:] as [String: Any]).merging(["entries": [[String: Any]]()]) { $1 }) : quiet($0) }
            let (store, id, chat) = ready(fake)
            store.agents[chat] = AgentRecord(agent: "claude")
            store.drafts[id] = "/compact"
            Check.that(store.send(from: id), "looks fine at Enter")
            Check.that(await Check.until { store.letters.first?.delivery == .failed("refused") }, "\(reads ?? "nil"): \(store.letters)")
            Check.that(fake.sends.isEmpty, "nothing is sent")
        }
        let untouched = FakeOrca { quiet($0) }
        let (early, tile, talk) = ready(untouched)
        early.agents[talk] = AgentRecord(agent: "claude")
        early.drafts[tile] = "/compact"
        Check.that(early.canSend(from: tile), "typed for Claude")
        early.agents[talk] = AgentRecord(agent: "cursor")
        Check.that(!early.send(from: tile) && untouched.calls.isEmpty && early.drafts[tile] == "/compact", "changed before Enter")
        let slow = FakeOrca { args in
            if args[1] == "read" { try? await Task.sleep(for: .milliseconds(200)) }
            return args[1] == "read" ? .success(["agent": "claude", "entries": [[String: Any]]()]) : quiet(args)
        }
        let (store, id, chat) = ready(slow)
        store.agents[chat] = AgentRecord(agent: "claude")
        store.drafts[id] = "/compact"
        store.send(from: id)
        store.agents[chat] = AgentRecord(agent: "cursor")
        Check.that(await Check.until { store.letters.first?.delivery == .failed("refused") } && slow.sends.isEmpty, "the list changed during the read")

        let unclear = FakeOrca { $0[1] == "read" ? .success(["agent": "claude", "entries": [[String: Any]]()]) : .failure(CallFailure(code: "lost", requestID: requestID, mayHaveRun: true)) }
        let (again, bot, there) = ready(unclear)
        again.agents[there] = AgentRecord(agent: "claude")
        again.drafts[bot] = "/compact"
        again.send(from: bot)
        Check.that(await Check.until { again.letters.first?.delivery == .unsure(canRetry: true) }, "unclear")
        again.agents[there] = AgentRecord(agent: "cursor")
        await again.outbox.retry(again.letters[0].id)?.value
        Check.that(unclear.sends.count == 1 && again.letters[0].delivery == .unsure(canRetry: true), "a repeat is held back and stays unclear")
        again.agents[there] = AgentRecord(agent: "claude")
        await again.outbox.retry(again.letters[0].id)?.value
        Check.that(unclear.sends.count == 2 && unclear.sends[1].contains(requestID), "and goes out as the same request")
    }

    await Check.test("a busy bot gets the message in line, or at once when asked") {
        let orca = FakeOrca { $0[1] == "read" ? .success(["state": "working", "entries": [[String: Any]]()]) : .success(["status": "accepted", "receipt": ["delivery": "admitted_queued"]]) }
        let (store, id, chat) = ready(orca)
        store.readings[chat] = Reading(talk: Talk(lines: [], working: true))
        store.drafts[id] = "first"
        Check.that(store.send(from: id), "sends")
        Check.that(await Check.until { store.letters.first?.delivery == .sent(queued: true) }, "queued")
        Check.that(orca.sends == [["agent", "send", "--id", session, "--text=first", "--json"]], "\(orca.sends)")
        store.drafts[id] = "wait"
        Check.that(store.send(from: id, now: true), "steers")
        Check.that(await Check.until { store.letters.last?.delivery == .sent(queued: true) && store.letters.count == 2 }, "taken")
        Check.that(orca.sends.last == ["agent", "send", "--id", session, "--text=wait", "--now", "--json"], "\(orca.sends)")
        Check.that(store.letters.map(\.now) == [false, true], "shown apart")
        store.agents[chat] = AgentRecord(agent: "claude")
        store.drafts[id] = "/compact"
        Check.that(!store.canSend(from: id, now: true) && store.canSend(from: id), "a command only waits in line")
    }

    await Check.test("what Orca says about the line wins over the guess before") {
        let orca = FakeOrca { $0[1] == "read" ? .success(["state": "working", "entries": [[String: Any]]()]) : .success(["status": "accepted", "receipt": ["delivery": "admitted_submitted"]]) }
        let out = await Wire(runner: orca).deliver("hi", to: ChatRef(chatID), retry: nil)
        Check.that(out.delivery == .sent(queued: false), "\(out.delivery)")
    }

    await Check.test("an unclear steer is repeated as the same steer") {
        let turn = NSLock()
        nonisolated(unsafe) var n = 0
        let orca = FakeOrca { args in
            if args[1] == "read" { return quiet(args) }
            return turn.withLock { n += 1; return n } == 1 ? .failure(CallFailure(code: "lost", requestID: requestID, mayHaveRun: true)) : quiet(args)
        }
        let box = Outbox(runner: orca)
        await box.send("wait", to: ChatRef(chatID), now: true)?.value
        await box.retry(box.letters[0].id)?.value
        Check.that(orca.sends.last == ["agent", "send", "--id", session, "--text=wait", "--now", "--retry-request", requestID, "--json"], "\(orca.sends)")
    }

    await Check.test("a message in line stays in sight until its turn") {
        let orca = FakeOrca { $0[1] == "read" ? .success(["state": "working", "entries": [[String: Any]]()]) : quiet($0) }
        let box = Outbox(runner: orca)
        let chat = ChatRef(chatID)
        await box.send("later", to: chat)?.value
        box.reconcile(chat: chat, mine: [], working: true, now: Date().addingTimeInterval(3600))
        Check.that(box.letters.count == 1, "an hour in line")
        box.reconcile(chat: chat, mine: [], working: false, now: Date().addingTimeInterval(3630))
        Check.that(box.letters.count == 1, "time to show up")
        box.reconcile(chat: chat, mine: ["later"], working: true)
        Check.that(box.letters.isEmpty, "its turn")
    }

    await Check.test("files go along with the text, once, and leave the field") {
        let orca = FakeOrca { quiet($0) }
        let (store, id, _) = ready(orca)
        store.drafts[id] = "Look"
        store.attach([URL(fileURLWithPath: "/tmp/a b.png"), URL(fileURLWithPath: "/tmp/a b.png"), URL(fileURLWithPath: "/tmp/dir", isDirectory: true)], to: id)
        Check.that(store.files[id]?.map(\.path) == ["/tmp/a b.png", "/tmp/dir"] && store.files[id]?.last?.folder == true, "\(store.files)")
        Check.that(store.send(from: id) && !store.send(from: id), "once")
        Check.that(await Check.until { orca.sends.count == 1 }, "sent")
        Check.that(orca.sends[0][4] == "--text=Look\n@\"/tmp/a b.png\"\n@/tmp/dir", "\(orca.sends[0])")
        Check.that(store.drafts[id] == "" && store.files[id] == nil, "the field is empty")
        store.attach((0..<30).map { URL(fileURLWithPath: "/tmp/\($0)") }, to: id)
        Check.that(store.files[id]?.count == Attach.most && store.snags[id] != nil, "not too many")
        store.files[id] = nil
        store.attach([URL(string: "https://example.com/a.png")!, URL(fileURLWithPath: "/tmp/a\u{202e}b")], to: id)
        Check.that(store.files[id]?.isEmpty == true && store.snags[id] == store.words.oddFile, "odd ones are refused")
    }

    await Check.test("a bot on another computer gets no files, and says why") {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let orca = FakeOrca { quiet($0) }
        let (store, id, _) = ready(orca, bin: PasteBin(folder: folder))
        store.bots[0].host = Host(on: "attic", name: "Attic")
        Check.that(!store.attach([URL(fileURLWithPath: "/tmp/a")], to: id) && store.paste(png(), to: id) == nil, "refused")
        Check.that(store.files[id] == nil && store.snags[id] == store.words.farFiles("Attic") && !FileManager.default.fileExists(atPath: folder.path), "\(store.snags)")
    }

    await Check.test("a pasted picture is kept in one private folder and cleaned") {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let bin = PasteBin(folder: folder)
        let (store, id, _) = ready(FakeOrca { quiet($0) }, bin: bin)
        let saving = store.paste(png(), to: id)
        Check.that(saving != nil && !store.canSend(from: id), "waits for the picture")
        await saving?.value
        guard let file = store.files[id]?.first else { return Check.that(false, "no file") }
        let facts = try FileManager.default.attributesOfItem(atPath: file.path)
        Check.that(Attach.isPasted(file.path) && file.image != nil && (facts[.posixPermissions] as? Int) == 0o600, "\(facts)")
        Check.that(store.canSend(from: id), "ready with a picture alone")
        store.detach(file, from: id)
        Check.that(!FileManager.default.fileExists(atPath: file.path), "removed with its chip")
        let old = bin.save(png(), now: Date(timeIntervalSinceNow: -8 * 24 * 3600))!
        let fresh = bin.save(png(), now: Date(timeIntervalSinceNow: -6 * 24 * 3600))!
        let other = folder.appending(path: "keep.png")
        try png().write(to: other)
        bin.sweep()
        Check.that(!FileManager.default.fileExists(atPath: old.path) && FileManager.default.fileExists(atPath: fresh.path) && FileManager.default.fileExists(atPath: other.path), "old ones go, others stay")
        bin.remove(other.path)
        bin.remove("/tmp/orca-paste-1790000000000-11111111-2222-4333-8444-555555555555.png")
        Check.that(FileManager.default.fileExists(atPath: other.path), "nothing it did not make")
        await store.paste(Data("no picture".utf8), to: id)?.value
        Check.that(store.snags[id] == store.words.notSaved && store.files[id]?.isEmpty == true, "says so")
        Check.that(PasteBin().save(png()) == nil, "a test run writes nothing")
    }

    await Check.test("the clipboard is read as files, then text, then a picture") {
        let file = URL(fileURLWithPath: "/tmp/a.png")
        Check.that(Pasted.read(board { $0.writeObjects([file as NSURL]) }) == .files([file]), "files")
        Check.that(Pasted.read(board { $0.setData(png(), forType: .png) }) == .image(png()), "picture")
        Check.that(Pasted.read(board { $0.setData(png(), forType: .png); $0.setString("x", forType: .string) }) == .other, "text first")
        Check.that(Pasted.read(board { $0.setString("https://example.com", forType: .string) }) == .other, "a web address is text")
    }

    await Check.test("Enter sends, but not while a word is being composed") {
        var text = "hi"
        var sent = 0
        var steered = 0
        let composer = Composer(text: Binding(get: { text }, set: { text = $0 }), height: .constant(20), label: "", onSend: { sent += 1 }, onEscape: {}, onFocus: { _ in }, onSteer: { steered += 1 })
        let owner = composer.makeCoordinator()
        let view = ComposerText(usingTextLayoutManager: false)
        view.delegate = owner
        view.string = "hi"
        view.setSelectedRange(NSRange(location: 2, length: 0))
        view.setMarkedText("ㄋㄧ", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        Check.that(view.hasMarkedText(), "composing")
        view.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        Check.that(sent == 0, "not sent while composing")
        view.string = "hi"
        view.unmarkText()
        view.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        Check.that(sent == 1 && !view.string.contains("\n"), "sent \(sent)")
        view.setSelectedRange(NSRange(location: 2, length: 0))
        view.doCommand(by: #selector(NSResponder.insertLineBreak(_:)))
        view.doCommand(by: #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)))
        Check.that(view.string == "hi\n\n" && sent == 1, "new lines are plain: \(view.string.debugDescription)")
        Check.that(view.registeredDraggedTypes.isEmpty, "files dropped on the field go to the dialog")
    }

    await Check.test("a file dropped on the open dialog is attached") {
        let scene = Scene.make("open", placement: .right, desk: .desktop, words: Words(chinese: false))!
        let dock = scene.dock
        let host = DockHost(rootView: DockView(dock: dock, store: dock.store))
        host.frame = CGRect(origin: .zero, size: dock.stage.layout.window)
        let panel = DockPanel()
        panel.contentView = host
        host.layoutSubtreeIfNeeded()
        Check.that(host.registeredDraggedTypes.contains(.fileURL), "listens")
        host.unregisterDraggedTypes()
        Check.that(host.registeredDraggedTypes.contains(.fileURL), "still listens")
        host.carries = { dock.offer($0) }
        host.lands = { dock.receive($0) }
        let drag = FakeDrag(board { $0.writeObjects([URL(fileURLWithPath: "/tmp/a.png") as NSURL]) })
        let id = dock.store.bots[0].id
        Check.that(host.draggingUpdated(drag) == [] && !dock.offered, "not outside the dialog")
        let f = dock.stage.frame
        dock.pointer(at: dock.stage.layout.toWindow(f.boxCenter, f.boxDepth / 2))
        Check.that(host.draggingUpdated(drag) == .copy && dock.offered, "shows it can land")
        Check.that(host.draggingUpdated(FakeDrag(board { $0.setString("x", forType: .string) })) == [] && !dock.offered, "text is not a file")
        _ = host.draggingUpdated(drag)
        Check.that(host.performDragOperation(drag) && !dock.offered && dock.store.files[id]?.map(\.path) == ["/tmp/a.png"], "attached")
        Check.that(dock.intent.pinned, "stays open")
        dock.store.bots[0].host = Host(on: "attic", name: "Attic")
        Check.that(host.draggingUpdated(drag) == [] && dock.offered, "a far bot shows why instead")
        host.draggingExited(drag)
        Check.that(!dock.offered, "gone")
    }
}

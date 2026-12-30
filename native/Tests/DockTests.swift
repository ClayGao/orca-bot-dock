import AppKit

@MainActor
func dockTests() async {
    let words = Words(chinese: false)

    @Sendable func answers(_ args: [String]) -> CallResult {
        let bots = (1...2).map { ["id": Fixtures.id($0), "name": "Bot \($0)"] }
        switch args.prefix(3).joined(separator: " ") {
        case "bot list --json": return .success(["bots": bots])
        case "agent list --json": return .success(["agents": [["orcaSessionId": "orca_session_id:\(chatID)", "state": "working"]]])
        case "bot chats --bot": return .success(["chats": args[3] == "Bot 1" ? [["id": chatID, "title": "", "home": true]] : []])
        case "bot item list": return .success(["items": args[4] == "Bot 2" ? [["status": "needs_you", "title": "t", "question": ["text": "Which one?"]]] : []])
        default: return .success(["state": "working", "entries": [["kind": "message", "role": "assistant", "text": "Hel"]]])
        }
    }

    await Check.test("a store fills from orca") {
        let store = Store(runner: FakeOrca { args in answers(args) }, words: words)
        store.start()
        Check.that(await Check.until { store.bots.map(\.state) == [.working, .waiting] }, "\(store.bots.map(\.state))")
        store.opened(store.bots.first?.id)
        Check.that(await Check.until { store.readings[ChatRef(chatID)]?.talk?.speaking == true }, "half a reply shows")
        Check.that(store.summary == "1 waiting", store.summary)
        store.stop()
    }

    await Check.test("a slow orca never holds up the dock") {
        let store = Store(runner: FakeOrca { _ in
            try? await Task.sleep(for: .seconds(20))
            return .failure(CallFailure(code: "timeout"))
        }, words: words)
        let dock = Dock(store: store, placement: .right, surroundings: Surroundings(screen: desk))
        store.start()
        try await Task.sleep(for: .milliseconds(50))
        let began = Date()
        dock.present(0)
        for _ in 0..<120 { dock.step(1 / 60); store.nudge() }
        dock.close()
        dock.finish()
        Check.that(Date().timeIntervalSince(began) < 1 && dock.stage.open == nil && dock.stage.still, "opens and closes in \(Date().timeIntervalSince(began)) s")
        store.stop()
    }

    await Check.test("a broken orca keeps what was read and says so") {
        let broken = NSLock()
        nonisolated(unsafe) var down = false
        let store = Store(runner: FakeOrca { args in
            if broken.withLock({ down }) { return .failure(CallFailure(code: "runtime_unavailable")) }
            return answers(args)
        }, words: words)
        store.start()
        _ = await Check.until { store.bots.first?.chat != nil }
        store.opened(store.bots[0].id)
        _ = await Check.until { store.readings[ChatRef(chatID)]?.talk != nil }
        broken.withLock { down = true }
        store.refreshAll()
        Check.that(await Check.until { store.phase == .closed && store.readings[ChatRef(chatID)]?.failure != nil }, "\(store.phase)")
        Check.that(store.bots.count == 2 && store.readings[ChatRef(chatID)]?.talk != nil, "keeps the last version")
        broken.withLock { down = false }
        store.refreshAll()
        Check.that(await Check.until { store.phase == .ready && store.readings[ChatRef(chatID)]?.failure == nil }, "comes back")
        store.stop()
    }

    await Check.test("the draft is sent once and cleared") {
        let orca = FakeOrca { args in args[1] == "send" ? .success(["status": "accepted"]) : answers(args) }
        let store = Store(runner: orca, words: words)
        store.start()
        _ = await Check.until { store.bots.first?.chat != nil }
        store.drafts[store.bots[0].id] = " hi there "
        let presses = (0..<5).map { _ in store.send(from: store.bots[0].id) }
        Check.that(presses == [true, false, false, false, false] && store.drafts[store.bots[0].id] == "", "\(presses)")
        Check.that(await Check.until { store.letters.first?.delivery == .sent(queued: true) }, "queued behind the running reply")
        Check.that(orca.sends.map { $0[4] } == ["--text=hi there"], "\(orca.sends)")
        store.stop()
    }

    await Check.test("the pointer finds only the black shape") {
        let dock = Dock(store: Fixtures.store(words, bots: 3), placement: .right, surroundings: Surroundings(screen: desk))
        let layout = dock.stage.layout
        Check.that(dock.zone(u: layout.slots[1].center, v: 0) == .avatar(1), "the very edge counts")
        Check.that(dock.zone(u: layout.slots[1].center, v: 200) == .outside, "closed: clicks go through")
        Check.that(dock.zone(u: 5, v: 5) == .outside, "beside the tray")
        dock.present(1)
        dock.finish()
        Check.that(dock.zone(u: layout.along / 2, v: 200) == .dialog, "open")
        Check.that(dock.zone(u: layout.along / 2, v: layout.dialogDepth + 12) == .outside, "the shadow is not a target")
        let low = dock.stage.frame.boxLow
        Check.that(dock.zone(u: low + 2, v: layout.dialogDepth - 2) == .outside, "outside the round corner")
    }

    await Check.test("the same bot stays open when the list changes") {
        let store = Fixtures.store(words, bots: 3)
        let dock = Dock(store: store, placement: .right, surroundings: Surroundings(screen: desk))
        dock.present(2)
        dock.finish()
        let id = store.bots[2].id
        store.bots.remove(at: 0)
        dock.sync()
        dock.finish()
        Check.that(dock.stage.open.flatMap(dock.botID) == id && dock.stage.opacity(of: 1) == 1, "\(String(describing: dock.stage.open))")
        store.bots.removeLast()
        dock.sync()
        dock.finish()
        Check.that(dock.stage.open == nil && dock.intent.open == nil, "closes with its bot")
    }

    await Check.test("a dock at rest has nothing to animate") {
        for place in Placement.allCases {
            let dock = Dock(store: Fixtures.store(words, bots: 8), placement: place, surroundings: Surroundings(screen: desk))
            Check.that(dock.stage.still, "\(place)")
            dock.present(3, sheet: .options)
            dock.finish()
            Check.that(dock.stage.still && dock.intent.wakeAt == nil, "\(place) open")
        }
    }

    await Check.test("a chat is ready before its dialog opens") {
        let dock = Dock(store: Fixtures.store(words, bots: 3), placement: .right, surroundings: Surroundings(screen: desk))
        dock.stage(hover: 2)
        Check.that(dock.stage.keeps(2) && dock.stage.open == nil, "kept while the pointer rests on it")
        Check.that(!dock.stage.keeps(1), "not the others")
    }

    await Check.test("a sweep over eight bots reads one chat at a time") {
        let orca = FakeOrca { args in
            switch args.prefix(2).joined(separator: " ") {
            case "bot list": return .success(["bots": (1...8).map { ["id": Fixtures.id($0), "name": "Bot \($0)"] }])
            case "bot chats": return .success(["chats": [["id": Fixtures.id(100 + Int(args[3].dropFirst(4))!), "title": "Chat"]]])
            case "agent read":
                try? await Task.sleep(for: .milliseconds(150))
                return .success(["state": "idle", "entries": [["kind": "message", "role": "assistant", "text": "Hi"]]])
            default: return .success([:])
            }
        }
        let store = Store(runner: orca, words: words)
        let dock = Dock(store: store, placement: .right, surroundings: Surroundings(screen: desk))
        store.start()
        _ = await Check.until { store.bots.count == 8 && store.bots.allSatisfy { $0.chat != nil } }
        Check.that(store.bots.count == 8 && store.bots.allSatisfy { $0.chat != nil }, "eight bots with chats")
        let reads = { orca.calls.filter { $0.starts(with: ["agent", "read"]) }.count }
        let at = { (slot: Int) in dock.stage.layout.toWindow(dock.stage.layout.slots[slot].center, 10) }
        for slot in 0..<8 { dock.pointer(at: at(slot)) }
        try await Task.sleep(for: .milliseconds(60))
        Check.that(reads() == 1, "\(reads()) reads during a sweep")
        _ = await Check.until { store.readings.count == 1 }
        for _ in 0..<4 { dock.pointer(at: at(1)); dock.pointer(at: at(0)) }
        try await Task.sleep(for: .milliseconds(400))
        let after = reads()
        for _ in 0..<4 { dock.pointer(at: at(1)); dock.pointer(at: at(0)) }
        try await Task.sleep(for: .milliseconds(400))
        Check.that(after <= 2 && reads() <= 2, "a chat that was read is not read again: \(after), \(reads())")
        store.stop()
    }

    await Check.test("resting on a bot takes neither the keyboard nor the clicks") {
        let dock = Dock(store: Fixtures.store(words, bots: 3), placement: .right, surroundings: Surroundings(screen: desk))
        let layout = dock.stage.layout
        let panel = DockPanel()
        let host = DockHost(rootView: DockView(dock: dock, store: dock.store))
        host.sizingOptions = []
        panel.setFrame(CGRect(origin: .zero, size: layout.window), display: false)
        panel.contentView = host
        func composers(_ view: NSView) -> [ComposerText] { (view as? ComposerText).map { [$0] } ?? view.subviews.flatMap(composers) }
        dock.stage(hover: 1)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        host.layoutSubtreeIfNeeded()
        Check.that(composers(host).count == 2, "the text field is ready: \(composers(host).count)")
        Check.that(!(panel.firstResponder is ComposerText) && !panel.isKeyWindow && !panel.isVisible, "and has no focus")
        Check.that(!dock.intent.pinned && dock.stage.open == nil, "nothing opened or pinned")
        dock.compose(true)
        Check.that(!dock.intent.pinned, "a closed dialog cannot be pinned")
        for field in composers(host) {
            let middle = field.convert(CGPoint(x: field.bounds.midX, y: field.bounds.midY), to: host.superview)
            let hit = host.hitTest(middle)
            Check.that(!(hit is NSTextView), "the hidden field takes no clicks")
        }
    }

    func gripPoint(_ dock: Dock) -> CGPoint {
        let layout = dock.stage.layout
        let screen = dock.surroundings.screen
        let at = layout.toWindow(dock.stage.frame.trayHigh + layout.gripLead, layout.gripLead)
        let origin = layout.origin(on: CGRect(origin: .zero, size: screen))
        return CGPoint(x: origin.x + at.x, y: screen.height - origin.y - layout.window.height + at.y)
    }

    func near(_ a: CGPoint, _ b: CGPoint) -> Bool { abs(a.x - b.x) < 1.5 && abs(a.y - b.y) < 1.5 }

    await Check.test("the handle can be held, and resting on it opens nothing") {
        for place in Placement.allCases {
            let dock = Dock(store: Fixtures.store(words, bots: 3), placement: place, surroundings: Surroundings(screen: desk))
            var now = 0.0
            dock.clock = { now }
            let layout = dock.stage.layout
            let at = layout.toWindow(layout.trayHigh + layout.gripLead, layout.gripLead)
            let (u, v) = layout.fromWindow(at)
            Check.that(dock.zone(u: u, v: v) == .grip, "\(place) handle")
            Check.that(dock.zone(u: u + 60, v: v) == .outside, "\(place) past the handle")
            dock.pointer(at: at)
            now = 2
            dock.wake()
            Check.that(dock.stage.open == nil && dock.stage.grip.target == 1, "\(place) lights up only")
            dock.present(1)
            dock.finish()
            Check.that(dock.zone(u: u, v: v) != .grip, "\(place) no handle beside an open dialog")
        }
    }

    await Check.test("dragging follows the pointer, changes edges, and is remembered") {
        let dock = Dock(store: Fixtures.store(words, bots: 3), placement: .right, surroundings: Surroundings(screen: desk))
        var saved: (Placement, [Placement: Double])?
        dock.onPlace = { saved = ($0, $1) }
        dock.present(1)
        dock.finish()
        dock.close()
        dock.finish()
        dock.grab(at: gripPoint(dock))
        for y in stride(from: 640.0, through: 800, by: 8) {
            let before = gripPoint(dock).y
            dock.drag(to: CGPoint(x: 1900, y: y))
            if y > 640 { Check.that(abs(gripPoint(dock).y - before - 8) < 0.01, "moves with the pointer at once") }
            dock.step(1 / 60)
        }
        Check.that(dock.placement == .right && abs(gripPoint(dock).y - 800) < 1.5, "along the edge: \(gripPoint(dock))")
        Check.that(saved == nil, "nothing is saved before letting go")
        dock.drag(to: CGPoint(x: 700, y: 20))
        dock.finish()
        Check.that(dock.stage.layout.placement == .top, "to the top")
        dock.drag(to: CGPoint(x: 15, y: 300))
        dock.finish()
        Check.that(dock.stage.layout.placement == .left && abs(gripPoint(dock).y - 300) < 25, "to the left: \(gripPoint(dock))")
        dock.drop()
        dock.drag(to: CGPoint(x: 1900, y: 900))
        dock.finish()
        Check.that(saved?.0 == .left && dock.placement == .left, "stays after letting go")
        let again = Dock(store: Fixtures.store(words, bots: 3), placement: saved!.0, spots: saved!.1, surroundings: Surroundings(screen: desk))
        Check.that(near(gripPoint(again), gripPoint(dock)), "the same place next time")
    }

    await Check.test("dragging anywhere keeps the dock and its dialogs on the screen") {
        for notch in [nil, Notch(width: 185, height: 32)] {
            let screen = notch == nil ? desk : CGSize(width: 1512, height: 982)
            for count in [1, 3, 8, 20] {
                let dock = Dock(store: Fixtures.store(words, bots: count), placement: .right, surroundings: Surroundings(screen: screen, notch: notch))
                dock.grab(at: gripPoint(dock))
                for i in 0..<60 {
                    let t = Double(i) / 60 * 2 * Double.pi
                    dock.drag(to: CGPoint(x: screen.width * (0.5 + 0.7 * cos(t)), y: screen.height * (0.5 + 0.7 * sin(t))))
                    dock.finish()
                    let one = dock.stage.layout
                    Check.that(one.trayLow >= 20 && one.trayHigh + Size.gripGap + 2 * one.gripRadius <= one.along, "\(one.placement) \(count) tray and handle")
                    for slot in 0..<count {
                        let c = one.dialogCenter(slot: slot)
                        Check.that(c - one.dialogLength / 2 >= 0 && c + one.dialogLength / 2 <= one.along, "\(one.placement) \(count) dialog")
                        if one.placement == .top, count <= 8 { Check.that(abs(one.slots[slot].center - c) < one.dialogLength / 2, "\(count) dialog hangs under its bot") }
                    }
                    if let notch, one.isTop {
                        let half = notch.width / 2
                        Check.that(one.slots.allSatisfy { abs($0.center - one.along / 2) > half + one.avatar / 2 - 0.1 }, "\(count) nothing under the notch")
                    }
                }
            }
        }
    }

    await Check.test("a press without a move is not a drag, and a drag opens nothing") {
        let dock = Dock(store: Fixtures.store(words, bots: 3), placement: .right, surroundings: Surroundings(screen: desk))
        var saves = 0
        dock.onPlace = { _, _ in saves += 1 }
        let start = gripPoint(dock)
        dock.grab(at: start)
        dock.drag(to: CGPoint(x: start.x + 1, y: start.y + 2))
        dock.drop()
        dock.finish()
        Check.that(saves == 0 && dock.spots.isEmpty && near(gripPoint(dock), start), "stays where it was")
        dock.grab(at: start)
        for y in stride(from: 100.0, through: 900, by: 20) {
            dock.drag(to: CGPoint(x: 1890, y: y))
            dock.pointer(at: dock.stage.layout.toWindow(dock.stage.layout.slots[1].center, 20))
            dock.wake()
            dock.step(1 / 60)
        }
        Check.that(dock.stage.open == nil && !dock.intent.pinned && dock.stage.hovered == nil, "no dialog on the way")
        dock.drop()
        Check.that(saves == 1 && dock.stage.open == nil, "saved once")
    }

    await Check.test("a smaller screen keeps the saved place on it") {
        for (place, spot) in [(Placement.right, 0.93), (.left, 0.05), (.top, 0.97), (.top, 0.0)] {
            for count in [1, 3, 8] {
                let dock = Dock(store: Fixtures.store(words, bots: count), placement: place, spots: [place: spot], surroundings: Surroundings(screen: CGSize(width: 3840, height: 2160)))
                for size in [CGSize(width: 1512, height: 982), CGSize(width: 1024, height: 640)] {
                    dock.surround(Surroundings(screen: size, notch: Notch(width: 185, height: 32)))
                    dock.finish()
                    let one = dock.stage.layout
                    let origin = one.origin(on: CGRect(origin: .zero, size: size))
                    Check.that(origin.x >= -0.1 && origin.y >= -0.1 && origin.x + one.window.width <= size.width + 0.1 && origin.y + one.window.height <= size.height + 0.1, "\(place) \(count) window")
                    Check.that(dock.stage.frame.trayLow >= 20 && dock.stage.frame.trayHigh + 40 <= one.along, "\(place) \(count) tray at \(size)")
                }
            }
        }
    }

    await Check.test("near the middle it settles in the middle, and going back mid-way goes back") {
        let dock = Dock(store: Fixtures.store(words, bots: 3), placement: .right, surroundings: Surroundings(screen: desk))
        let start = gripPoint(dock)
        dock.grab(at: start)
        dock.drag(to: CGPoint(x: start.x, y: start.y + 4))
        dock.drag(to: CGPoint(x: start.x, y: start.y + 14))
        Check.that(abs(gripPoint(dock).y - start.y - 14) < 0.01, "in the hand, not pulled to the middle")
        dock.drop()
        dock.finish()
        Check.that(dock.spots[.right] == 0.5 && near(gripPoint(dock), start), "rests in the middle")
        dock.place(.top)
        dock.step(1 / 60)
        dock.place(.right)
        dock.finish()
        Check.that(dock.stage.layout.placement == .right && dock.stage.visible && dock.stage.frame.out > 0.99, "back on the right")
        dock.grab(at: start)
        dock.setVisible(false)
        Check.that(dock.drag == nil, "hiding lets go")
    }

    await Check.test("a press on the handle reaches the dock and leaves the keyboard alone") {
        let dock = Dock(store: Fixtures.store(words, bots: 3), placement: .left, surroundings: Surroundings(screen: desk))
        let layout = dock.stage.layout
        let panel = DockPanel()
        let host = DockHost(rootView: DockView(dock: dock, store: dock.store))
        host.sizingOptions = []
        panel.setFrame(CGRect(origin: .zero, size: layout.window), display: false)
        panel.contentView = host
        host.layoutSubtreeIfNeeded()
        host.grips = { point in
            let (u, v) = dock.stage.layout.fromWindow(point)
            return dock.zone(u: u, v: v) == .grip
        }
        var seen: [String] = []
        host.grab = { seen.append("grab") }
        host.pull = { seen.append("pull") }
        host.drop = { seen.append("drop") }
        let inside = host.convert(layout.toWindow(layout.trayHigh + layout.gripLead, layout.gripLead), to: nil)
        for kind in [NSEvent.EventType.leftMouseDown, .leftMouseDragged, .leftMouseUp] {
            let event = NSEvent.mouseEvent(with: kind, location: inside, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            Check.that(host.hitTest(host.superview!.convert(inside, from: nil)) === host, "\(kind) hits the dock")
            switch kind {
            case .leftMouseDown: host.mouseDown(with: event)
            case .leftMouseDragged: host.mouseDragged(with: event)
            default: host.mouseUp(with: event)
            }
        }
        Check.that(seen == ["grab", "pull", "drop"], "\(seen)")
        Check.that(!panel.isKeyWindow && !panel.isVisible && !host.needsPanelToBecomeKey, "no keyboard")
    }

    await Check.test("saved positions survive a restart and old files still load") {
        let path = NSTemporaryDirectory() + "bot-dock-prefs-\(UUID().uuidString).json"
        defer { try? FileManager.default.removeItem(atPath: path) }
        var prefs = Prefs()
        prefs.place = .left
        prefs.spots = ["left": 0.8, "top": 7, "moon": 0.1]
        prefs.save(path)
        Check.that(Prefs.load(path).places == [.left: 0.8, .top: 1], "\(Prefs.load(path).places)")
        try Data(#"{"place":"top","hidden":false}"#.utf8).write(to: URL(fileURLWithPath: path))
        Check.that(Prefs.load(path).place == .top && Prefs.load(path).places.isEmpty, "a file without positions")
    }

    await Check.test("the dialog is as tall as its chat, and only grows while it is open") {
        for place in Placement.allCases {
            let store = Fixtures.store(words, bots: 3)
            let dock = Dock(store: store, placement: place, surroundings: Surroundings(screen: desk))
            @MainActor func say(_ slot: Int, _ talk: Double) {
                dock.measured(.header, 60, for: store.bots[slot].id)
                dock.measured(.composer, 64, for: store.bots[slot].id)
                dock.measured(.talk, talk, for: store.bots[slot].id, chat: store.bots[slot].chat)
            }
            @MainActor func tall() -> Double { place == .top ? dock.stage.frame.boxDepth - dock.stage.frame.trayDepth : 2 * dock.stage.frame.boxHalf }
            say(0, 50); say(1, 250); say(2, 4000)
            let window = dock.stage.layout.window
            let tray = dock.stage.frame.trayLow
            dock.present(0); dock.finish()
            Check.that(abs(tall() - 300) < 0.1, "\(place) shortest \(tall())")
            Check.that(dock.stage.openness > 0.99 && dock.stage.frame.contentOpacity > 0.99, "\(place) short and fully open")
            let bottom = dock.stage.frame.boxHigh
            say(0, 300)
            dock.step(1 / 60)
            Check.that(tall() < 330, "\(place) grows smoothly")
            dock.finish()
            Check.that(abs(tall() - 425) < 0.1, "\(place) follows \(tall())")
            if place != .top { Check.that(abs(dock.stage.frame.boxHigh - bottom) < 0.1, "\(place) the text field stays put") }
            say(0, 200)
            dock.present(0)
            dock.finish()
            Check.that(abs(tall() - 425) < 0.1, "\(place) does not shrink while open")
            dock.show(.options)
            dock.measured(.sheet, 470, for: store.bots[0].id)
            dock.finish()
            Check.that(abs(tall() - 470) < 0.1, "\(place) room for the menu")
            dock.show(nil)
            dock.finish()
            Check.that(abs(tall() - 425) < 0.1, "\(place) and back")
            dock.present(2); dock.finish()
            Check.that(abs(tall() - dock.stage.layout.tallest) < 0.1, "\(place) tallest")
            dock.present(1); dock.step(1 / 60)
            dock.close(); dock.finish()
            dock.present(0); dock.finish()
            Check.that(abs(tall() - 325) < 0.1, "\(place) smaller after opening again \(tall())")
            store.choose(chat: store.bots[0].chats[1].id, for: store.bots[0].id)
            dock.measured(.header, 61, for: store.bots[0].id)
            Check.that(abs(dock.stage.tall.target - 325) < 0.1, "\(place) waits for the other chat")
            dock.measured(.talk, 60, for: store.bots[0].id, chat: store.bots[0].chat)
            dock.finish()
            Check.that(abs(tall() - 300) < 0.1, "\(place) another chat may be shorter")
            Check.that(dock.stage.layout.window == window && dock.stage.frame.trayLow == tray, "\(place) window and avatars stay")
        }
    }

    await Check.test("the larger size grows from the same edge, keeps the text in view, and is remembered") {
        for place in Placement.allCases {
            let store = Fixtures.store(words, bots: 3)
            let dock = Dock(store: store, placement: place, surroundings: Surroundings(screen: desk))
            var saved: [(CGSize?, CGSize)] = []
            dock.onSize = { saved.append(($0, $1)) }
            dock.present(1); dock.finish()
            let normal = dock.stage.frame
            let window = dock.stage.layout.window
            for large in [true, false] {
                var last = dock.stage.frame
                dock.toggleSize()
                Check.that(dock.isLarge == large, "\(place) switched")
                var frames = 0
                while !dock.stage.still, frames < 400 {
                    dock.step(1 / 120)
                    frames += 1
                    let f = dock.stage.frame
                    Check.that(f.contentOpacity > 0.95, "\(place) text stays, \(f.contentOpacity)")
                    Check.that(abs(f.boxDepth - last.boxDepth) < 40 && abs(f.boxHalf - last.boxHalf) < 40, "\(place) no jump")
                    let layout = dock.stage.layout
                    Check.that(f.boxDepth + 20 < (layout.isTop ? layout.window.height : layout.window.width), "\(place) never cut by its window")
                    Check.that(f.trayLow == last.trayLow, "\(place) avatars stay")
                    last = f
                }
                Check.that(frames < 400, "\(place) settles")
            }
            let after = dock.stage.frame
            Check.that(abs(after.boxDepth - normal.boxDepth) < 0.1 && abs(after.boxHalf - normal.boxHalf) < 0.1 && dock.stage.layout.window == window, "\(place) back as it was")
            Check.that(saved.count == 2 && saved[0].0 == Size.large && saved[1].0 == nil, "\(place) \(saved)")
        }
    }

    await Check.test("an edge follows the pointer, within limits, and only when a chat is open") {
        for place in Placement.allCases {
            let store = Fixtures.store(words, bots: 3)
            let dock = Dock(store: store, placement: place, surroundings: Surroundings(screen: desk))
            var saved: [CGSize?] = []
            dock.onSize = { size, _ in saved.append(size) }
            @MainActor func screen(_ u: Double, _ v: Double) -> CGPoint {
                let layout = dock.stage.layout
                let along = u + ((place == .top ? desk.width : desk.height) - layout.along) / 2
                return switch place {
                case .left: CGPoint(x: v, y: along)
                case .right: CGPoint(x: desk.width - v, y: along)
                case .top: CGPoint(x: along, y: v)
                }
            }
            let far = { () -> Zone in dock.zone(u: dock.stage.frame.boxCenter, v: dock.stage.frame.boxDepth - 1) }
            if case .edge = far() { Check.that(false, "closed") }
            dock.present(1)
            for _ in 0..<4 { dock.step(1 / 60) }
            if case .edge = far() { Check.that(false, "still opening") }
            dock.finish()
            Check.that(far() == .edge(Edges(far: true)), "\(place) far edge \(far())")
            let f = dock.stage.frame
            Check.that(dock.zone(u: f.boxHigh - 1, v: f.boxDepth / 2 + 20) == .edge(Edges(high: true)), "\(place) side edge")
            Check.that(dock.zone(u: f.boxHigh - 9, v: f.boxDepth - 9) == .edge(Edges(far: true, high: true)), "\(place) corner")
            Check.that(dock.zone(u: f.boxCenter, v: f.boxDepth / 2) == .dialog && dock.zone(u: f.boxHigh + 12, v: f.boxDepth / 2) == .outside, "\(place) inside and outside")
            dock.grasp(Edges(far: true, high: true))
            for step in 1...20 {
                let (u, v) = (f.boxHigh + Double(step) * 3, f.boxDepth + Double(step) * 8)
                dock.pull(to: screen(u, v))
                dock.step(1 / 60)
                Check.that(abs(dock.stage.frame.boxHigh - u) < 0.5 && abs(dock.stage.frame.boxDepth - v) < 0.5, "\(place) follows: \(dock.stage.frame.boxHigh) for \(u), \(dock.stage.frame.boxDepth) for \(v)")
            }
            dock.pointer(at: CGPoint(x: -400, y: -400))
            Check.that(dock.stage.open == 1 && dock.intent.pinned, "\(place) stays open while pulled")
            dock.pull(to: screen(dock.stage.layout.along * 2, 5000)); dock.step(1 / 60)
            Check.that(dock.stage.frame.boxHigh < dock.stage.layout.along && dock.stage.frame.boxDepth < (place == .top ? desk.height : desk.width) * 0.95, "\(place) largest")
            dock.pull(to: screen(dock.stage.frame.boxCenter, 60)); dock.step(1 / 60)
            Check.that(dock.stage.layout.dialogSize.width >= Size.narrowest - 0.1 && dock.stage.layout.dialogSize.height >= 299, "\(place) smallest \(dock.stage.layout.dialogSize)")
            Check.that(saved.isEmpty, "\(place) saved at the end only")
            dock.letGo()
            dock.finish()
            Check.that(saved.count == 1 && saved[0] == dock.stage.layout.dialogSize, "\(place) saved \(saved)")
            let size = dock.stage.layout.dialogSize
            dock.toggleSize(); dock.finish(); dock.toggleSize(); dock.finish()
            Check.that(dock.stage.layout.dialogSize == size, "\(place) the button comes back to it")
            dock.close()
            Check.that(dock.pulling == nil && dock.edge == nil, "\(place) nothing held")
        }
    }

    await Check.test("a saved size survives a restart, and a broken one is dropped") {
        let path = NSTemporaryDirectory() + "bot-dock-size-\(UUID().uuidString).json"
        defer { try? FileManager.default.removeItem(atPath: path) }
        var prefs = Prefs()
        prefs.size = [700, 610]
        prefs.usual = [700, 610]
        prefs.save(path)
        Check.that(Prefs.size(Prefs.load(path).size) == CGSize(width: 700, height: 610), "kept")
        for bad in [nil, [], [1], [-5, 300], [.infinity, 2], [1, 2, 3]] as [[Double]?] { Check.that(Prefs.size(bad) == nil, "\(String(describing: bad))") }
        for place in Placement.allCases {
            let small = DockLayout.make(placement: place, count: 8, screen: CGSize(width: 1024, height: 640), notch: nil, labelWidth: 60, dialog: CGSize(width: 5000, height: 5000))
            Check.that(small.window.width <= 1024 && small.window.height <= 640 && small.dialogLength < small.along, "\(place) fits a small screen")
        }
    }

    await Check.test("a link to an item opens its question, or its description") {
        let orca = FakeOrca { args in
            args.contains("27") ? .success(["item": ["number": 27, "title": "Pots", "status": "done", "description": "Two pots", "doneMeans": "x"], "events": [[String: Any]]()]) : .failure(CallFailure(code: "not_found"))
        }
        let store = Store(runner: orca, words: words)
        store.bots = Fixtures.store(words, bots: 2).bots
        store.bots[1].host = Host(on: "attic", name: "Attic")
        Fixtures.ask(store, 0)
        let dock = Dock(store: store, placement: .right, surroundings: Surroundings(screen: desk))
        dock.present(0); dock.finish()
        store.folded = [store.bots[0].id]
        Check.that(dock.follow(URL(string: "item:12")!, from: store.bots[0]) && dock.sheet == nil && store.folded.isEmpty && orca.calls.allSatisfy { !$0.contains("12") }, "a waiting question")
        Check.that(dock.follow(URL(string: "item:27")!, from: store.bots[0]) && dock.sheet == .item, "another item")
        Check.that(await Check.until { store.peek?.info?.description == "Two pots" }, "read")
        Check.that(dock.follow(URL(string: "item:27")!, from: store.bots[1]) && dock.sheet == .item, "from a bot elsewhere")
        Check.that(await Check.until { store.peek?.info != nil } && orca.calls.last?.suffix(3) == ["--environment", "attic", "--json"], "asks that computer")
        Check.that(dock.follow(URL(string: "item:7")!, from: store.bots[0]), "a missing one")
        Check.that(await Check.until { store.peek?.failed == true }, "says so")
        Check.that(!dock.follow(URL(string: "https://example.com")!, from: store.bots[0]), "web links go on")
    }

    await Check.test("pictures are only read from Orca's own places") {
        let room = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "pictures-\(UUID().uuidString)")
        let other = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "private-\(UUID().uuidString)")
        for folder in [room, other] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let data = Fixtures.picture().tiffRepresentation.flatMap(NSBitmapImageRep.init)!.representation(using: .png, properties: [:])!
        for file in [room.appending(path: "a b.png"), other.appending(path: "secret.png"), room.appending(path: "notes.txt")] { try data.write(to: file) }
        try FileManager.default.createSymbolicLink(at: room.appending(path: "trick.png"), withDestinationURL: other.appending(path: "secret.png"))
        let places = [String(cString: realpath(room.path, nil)!) + "/"]
        for (path, fine) in [("/a b.png", true), ("/a%20b.png", true), ("/trick.png", false), ("/notes.txt", false), ("/none.png", false), ("/../\(other.lastPathComponent)/secret.png", false)] {
            Check.that((Pictures.file(room.path + path, places: places) != nil) == fine, path)
        }
        Check.that(Pictures.file("a.png", places: places) == nil && Pictures.file("https://example.com/a.png", places: places) == nil, "no relative paths, no network")
        let loaded = await Pictures.load(room.appending(path: "a b.png"))
        Check.that(loaded != nil, "loads")
    }

    await Check.test("at least fifteen messages are on screen to scroll, earlier ones one press away") {
        let store = Fixtures.store(words, bots: 1)
        let chat = store.bots[0].chat!
        var lines: [Line] = []
        for n in 0..<70 { lines += [.bot("\(n)"), .tools([ToolUse(name: "x", count: 1)])] }
        let talk = Talk(lines: lines)
        let shown = { lines.count - store.start(of: talk, in: chat) }
        Check.that(shown() >= 2 * 15 && shown() < 60, "\(shown())")
        store.showEarlier(in: chat)
        Check.that(shown() >= 60, "more")
        for _ in 0..<4 { store.showEarlier(in: chat) }
        Check.that(shown() == lines.count, "all")
    }

    await Check.test("avatars come from the bot folders, and only from there") {
        let root = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: UUID().uuidString)
        let picture = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 4, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!.representation(using: .png, properties: [:])!
        for (n, avatar) in ["upload:1", "mascot:H2", "upload:2"].enumerated() {
            let folder = root.appending(path: "b\(n)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONSerialization.data(withJSONObject: ["id": Fixtures.id(n), "avatar": avatar]).write(to: folder.appending(path: "bot.json"))
            try (n == 2 ? Data("no".utf8) : picture).write(to: folder.appending(path: "avatar.png"))
        }
        let found = await Avatars(root: root).load(for: (0..<4).map(Fixtures.id))
        Check.that(found.compactMapValues { $0 }.keys.sorted() == [Fixtures.id(0)], "\(found)")
    }

    await Check.test("every scene draws in both languages") {
        for name in Scene.names {
            Check.that(Scene.make(name, placement: .top, desk: .laptop, words: words) != nil, name)
        }
        Check.that(Scene.make("nope", placement: .top, desk: .laptop, words: words) == nil, "unknown")
    }
}

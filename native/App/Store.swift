import AppKit
import Observation

struct Bot: Identifiable, Equatable {
    let id: String
    var name: String
    var host: Host?
    var away = false
    var tint = 0
    var image: NSImage?
    var chats: [ChatRecord] = []
    var chat: ChatRef?
    var asks: [Ask] = []
    var working = false
    var blocked = false
    var sending = false
    var closed: Set<ChatRef> = []

    var raw: String { host.map { String(id.dropLast($0.on.count + 1)) } ?? id }
    var open: Int { asks.count { !$0.done } }
    var state: BotState { away ? .quiet : open > 0 || blocked ? .waiting : working ? .working : .quiet }
    var record: ChatRecord? { chats.first { $0.id == chat } }

    var initial: String {
        name.first { $0.isLetter || $0.isNumber }.map { String($0).uppercased() } ?? "?"
    }
}

struct Reading: Equatable {
    var talk: Talk?
    var failure: String?
    var history = History()
}

struct Peek: Equatable {
    var number: Int
    var host: String?
    var info: ItemInfo?
    var failed = false
}

enum Job: Hashable {
    case bots
    case agents(String?)
    case items(String?)
    case chats(String?)
    case talk(ChatRef)
}

enum Link {
    case up, away
}

enum Phase: Equatable {
    case loading, ready, closed, failed
}

@MainActor
@Observable
final class Store {
    var phase = Phase.loading
    var bots: [Bot] = []
    var readings: [ChatRef: Reading] = [:]
    var letters: [Outgoing] = []
    var drafts: [String: String] = [:]
    var files: [String: [Enclosure]] = [:]
    var snags: [String: String] = [:]
    var saving: [String: Int] = [:]
    var replies: [AskKey: Reply] = [:]
    var inquiries: [AskKey: Inquiry] = [:]
    var picks: [AskKey: [Pick]] = [:]
    var steps: [AskKey: Int] = [:]
    var shown: [String: AskKey] = [:]
    var folded: Set<String> = []
    var peek: Peek?
    var agents: [ChatRef: AgentRecord] = [:]

    var earlier: [ChatRef: Int] = [:]

    @ObservationIgnored let words: Words
    @ObservationIgnored let bin: PasteBin
    @ObservationIgnored let outbox: Outbox
    @ObservationIgnored let answers: Answers
    @ObservationIgnored var looking: Set<AskKey> = []
    @ObservationIgnored var looked: [AskKey: Double] = [:]
    @ObservationIgnored private(set) var openedAt = 0.0
    @ObservationIgnored private var movedAt = -1.0
    @ObservationIgnored var tapGuard = Tuning.tapGuard
    @ObservationIgnored private let runner: OrcaRunning
    @ObservationIgnored private let avatars: Avatars
    @ObservationIgnored private var openBot: String?
    @ObservationIgnored private var due: [Job: Double] = [:]
    @ObservationIgnored private var misses: [Job: Int] = [:]
    @ObservationIgnored private var busy: Set<Job> = []
    @ObservationIgnored private var links: [String: Link] = [:]
    @ObservationIgnored private var tried: [String: Double] = [:]
    @ObservationIgnored private var missing = false
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored var onOpenInOrca: () -> Void = {}
    @ObservationIgnored var onOpenLink: (URL) -> Void = { _ in }

    init(runner: OrcaRunning, words: Words, avatars: Avatars = Avatars(), bin: PasteBin = PasteBin(), hold: Duration = .seconds(Tuning.answerHold)) {
        self.runner = runner
        self.words = words
        self.avatars = avatars
        self.bin = bin
        outbox = Outbox(runner: runner)
        answers = Answers(runner: runner, hold: hold)
        outbox.changed = { [weak self] in
            guard let self else { return }
            self.letters = self.outbox.letters
        }
        outbox.agent = { [weak self] in self?.agents[$0]?.agent }
        answers.changed = { [weak self] in self?.applyReplies() }
        answers.learned = { [weak self] in self?.replace($0, $1, stopped: true) }
        answers.chatIsClosed = { [weak self] chat in self?.bots.contains { $0.closed.contains(chat) } ?? false }
    }

    var waiting: Int { bots.reduce(0) { $0 + ($1.state == .waiting ? max($1.open, 1) : 0) } }
    var working: Int { bots.filter { $0.state == .working }.count }
    var summary: String { phase == .closed ? "" : words.summary(waiting: waiting, working: working) }

    func bot(_ id: String) -> Bot? { bots.first { $0.id == id } }

    func label(_ bot: Bot) -> String {
        let state = bot.away ? words.away(bot.host?.name ?? "") : bot.sending ? words.sendingAnswer : words.state(bot.state)
        return [bot.name, bot.host?.name, state].compactMap { $0 }.joined(separator: ", ")
    }

    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.kick()
                let wait = self.untilNext()
                try? await Task.sleep(for: .seconds(wait), tolerance: .seconds(wait > 2 ? 0.5 : 0.05))
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
    }

    func quit() {
        answers.quit()
        stop()
    }

    var uptime: Double { now }
    func moved() { movedAt = now }
    func steady() -> Bool { now - movedAt >= tapGuard }
    func refused(_ failure: CallFailure, on host: String?) { note(failure, on: host) }
    func run(_ command: OrcaCommand) async { _ = await runner.run(command) }
    func fetch(_ command: OrcaCommand) async -> CallResult { await runner.run(command) }

    func answered(_ question: Question) {
        let host = question.key.host
        due[.items(host)] = min(due[.items(host), default: 0], now + 1.5)
        if let chat = question.chat { due[.talk(chat)] = 0 }
        if host == nil { due[.agents(nil)] = 0 }
        restart()
    }

    private func restart() {
        guard loop != nil else { return }
        stop()
        start()
    }

    func nudge() {
        let soon = now + 0.25
        for job in [Job.agents(nil), .items(nil)] where due[job, default: 0] > soon { due[job] = soon }
        if let chat = openChat, chat.host == nil { due[.talk(chat)] = min(due[.talk(chat), default: soon], soon) }
        restart()
    }

    func retry(_ id: String) {
        guard let host = bot(id)?.host?.on else { return refreshAll() }
        misses[.agents(host)] = 0
        due[.agents(host)] = 0
        if let chat = bot(id)?.chat { due[.talk(chat)] = 0 }
        restart()
    }

    func refreshAll() {
        due = [:]
        misses = [:]
        restart()
    }

    func opened(_ id: String?) {
        guard openBot != id else { return }
        openBot = id
        openedAt = now
        if let id, let bot = bot(id), ask(for: bot)?.done == true { shown[id] = nil }
        if let id { look(at: id) }
        if let chat = openChat { due[.talk(chat)] = 0 }
        if let bot = id.flatMap(bot) {
            let job = Job.agents(bot.host?.on)
            let soon = if let host = bot.host?.on {
                links[host] == .up ? now + Tuning.farAgentsEveryOpen : tried[host, default: 0] + Tuning.awayRetry
            } else {
                now + Tuning.agentsEveryOpen
            }
            due[job] = min(due[job, default: 0], soon)
        }
        restart()
    }

    func warm(_ id: String) {
        guard loop != nil, let chat = bot(id)?.chat, readings[chat]?.talk == nil, reachable(chat.host) else { return }
        guard !busy.contains(where: { if case .talk = $0 { true } else { false } }), due[.talk(chat), default: 0] <= now else { return }
        begin(.talk(chat), every: Tuning.talkEveryQuiet)
    }

    func choose(chat: ChatRef, for id: String) {
        guard let at = bots.firstIndex(where: { $0.id == id }), bots[at].chats.contains(where: { $0.id == chat }) else { return }
        bots[at].chat = chat
        due[.talk(chat)] = 0
        restart()
    }

    @discardableResult
    func send(from id: String, now: Bool = false) -> Bool {
        guard canSend(from: id, now: now), let chat = bot(id)?.chat else { return false }
        let text = composed(for: id)
        let seen = mine(in: chat).filter { Commands.tidy($0) == text }.count
        guard let task = outbox.send(text, to: chat, seenBefore: seen, now: now) else { return false }
        drafts[id] = ""
        files[id] = nil
        snags[id] = nil
        Task {
            await task.value
            self.due[.talk(chat)] = 0
            if chat.host == nil { self.nudge() } else { self.restart() }
        }
        return true
    }

    private var now: Double { ProcessInfo.processInfo.systemUptime }

    private var openChat: ChatRef? { openBot.flatMap { bot($0)?.chat } }
    private func reachable(_ host: String?) -> Bool { host.map { links[$0] == .up } ?? true }

    private var hosts: [String] {
        bots.reduce(into: []) { found, bot in
            if let on = bot.host?.on, !found.contains(on) { found.append(on) }
        }
    }

    private func mine(in chat: ChatRef) -> [String] {
        readings[chat]?.talk?.lines.compactMap { if case .mine(let text) = $0 { text } else { nil } } ?? []
    }

    private func jobs() -> [(key: Job, every: Double)] {
        let openHost = openBot.flatMap { bot($0)?.host?.on }
        var jobs: [(key: Job, every: Double)] = [(.bots, missing ? Tuning.botsEveryMissing : Tuning.botsEvery), (.agents(nil), openBot == nil ? Tuning.agentsEvery : Tuning.agentsEveryOpen)]
        if bots.isEmpty { return phase == .ready ? [(.bots, 20)] : [(.bots, 5)] }
        if bots.contains(where: { $0.host == nil }) { jobs += [(.items(nil), Tuning.itemsEvery), (.chats(nil), Tuning.chatsEvery)] }
        for host in hosts {
            jobs.append((.agents(host), openHost == host ? Tuning.farAgentsEveryOpen : Tuning.farAgentsEvery))
            if links[host] == .up { jobs += [(.items(host), Tuning.farItemsEvery), (.chats(host), Tuning.farChatsEvery)] }
        }
        if let chat = openChat, reachable(chat.host) {
            let working = readings[chat]?.talk?.working == true || outbox.isSending(to: chat)
            jobs.append((.talk(chat), working ? Tuning.talkEveryWorking : Tuning.talkEveryQuiet))
        }
        return jobs
    }

    private func untilNext() -> Double {
        let next = jobs().filter { !busy.contains($0.key) }.map { due[$0.key, default: 0] - now }.min() ?? 1
        return min(max(next, 0.05), 30)
    }

    private func kick() {
        for job in jobs() where !busy.contains(job.key) && due[job.key, default: 0] <= now { begin(job.key, every: job.every) }
    }

    private func begin(_ key: Job, every: Double) {
        busy.insert(key)
        Task {
            let began = self.now
            let fine = await self.perform(key)
            let took = self.now - began
            self.busy.remove(key)
            let missed = fine ? 0 : self.misses[key, default: 0] + 1
            self.misses[key] = missed
            let every = self.jobs().first { $0.key == key }?.every ?? every
            self.due[key] = self.now + (fine ? max(every, took * 2) : Self.pause(key, missed: missed, base: max(every, took * 2)))
            self.restart()
        }
    }

    static func pause(_ job: Job, missed: Int, base: Double) -> Double {
        if case .agents(.some) = job { return min(Tuning.awaySlowest, Tuning.awayRetry * pow(2, Double(min(missed, 5) - 1))) }
        return min(Tuning.slowestRetry, max(base, 2 * pow(2, Double(min(missed, 5)))))
    }

    private func perform(_ job: Job) async -> Bool {
        switch job {
        case .bots: await readBots()
        case .agents(let host): await readAgents(host)
        case .items(let host): await eachBot(on: host) { try Commands.items(bot: $0, on: host) } keep: { $0.asks = self.kept(Records.asks($1, on: host), in: $0) }
        case .chats(let host): await eachBot(on: host) { try Commands.chats(bot: $0, on: host) } keep: {
            self.keep(chats: Records.chats($1, on: host), in: &$0)
            $0.closed = Records.closedChats($1, on: host)
        }
        case .talk(let chat): await readTalk(chat)
        }
    }

    private func note(_ failure: CallFailure, on host: String?) {
        if let host {
            if failure.hostIsAway { link(host, .away) }
            return
        }
        if ["runtime_unavailable", "not_found", "spawn_failed"].contains(failure.code) {
            phase = .closed
        } else if bots.isEmpty {
            phase = .failed
        }
        changed()
    }

    private func link(_ host: String, _ next: Link) {
        let before = links[host]
        guard before != next else { return }
        links[host] = next
        switch next {
        case .up:
            due[.items(host)] = 0
            due[.chats(host)] = 0
            if let chat = openChat, chat.host == host { due[.talk(chat)] = 0 }
            if before == .away { due[.bots] = 0 }
        case .away:
            due[.agents(host)] = now + Tuning.awayRetry
        }
        applyStates()
    }

    private func readBots() async -> Bool {
        switch await runner.run(Commands.bots()) {
        case .failure(let failure):
            note(failure, on: nil)
            return false
        case .success(let result):
            let rows = Records.bots(result)
            let images = await avatars.load(for: rows.filter { $0.host == nil }.map(\.raw))
            let lost = Records.unreachable(result)
            let kept = bots.enumerated().filter { _, bot in
                guard let host = bot.host, lost.contains(host.name) else { return false }
                return !rows.contains { $0.host?.on == host.on }
            }
            let fresh = rows.contains { row in !bots.contains { $0.id == row.id } }
            var used = Set(bots.filter { bot in rows.contains { $0.id == bot.id } || kept.contains { $0.element.id == bot.id } }.map(\.tint))
            var next = rows.map { row in
                var bot = bot(row.id) ?? {
                    let tint = (0...used.count).first { !used.contains($0) } ?? 0
                    used.insert(tint)
                    return Bot(id: row.id, name: row.name, tint: tint)
                }()
                bot.name = row.name
                bot.host = row.host
                bot.away = row.host.map { links[$0.on] == .away } ?? false
                bot.image = row.host == nil ? images[row.raw] ?? nil : nil
                return bot
            }
            for (at, bot) in kept { next.insert(bot, at: min(at, next.count)) }
            bots = next
            missing = !lost.isSubset(of: Set(kept.compactMap { $0.element.host?.name }))
            for host in Set(kept.compactMap { $0.element.host?.on }) where links[host] == .up { due[.agents(host)] = 0 }
            links = links.filter { hosts.contains($0.key) }
            phase = .ready
            if fresh {
                for host in [nil] + hosts.map(Optional.some) where reachable(host) {
                    for job in [Job.agents(host), .items(host), .chats(host)] { due[job] = 0 }
                }
            }
            changed()
            return true
        }
    }

    private func readAgents(_ host: String?) async -> Bool {
        guard let command = try? Commands.agents(on: host) else { return false }
        if let host { tried[host] = now }
        switch await runner.run(command) {
        case .failure(let failure):
            if let host { link(host, .away) } else { note(failure, on: nil) }
            return false
        case .success(let result):
            if host == nil, phase == .closed { phase = .ready }
            let before = agents
            let next = before.filter { $0.key.host != host }.merging(Records.agents(result, on: host)) { $1 }
            if next != before { agents = next }
            if let host {
                link(host, .up)
                let turned = bots.contains { bot in bot.host?.on == host && bot.chats.contains { before[$0.id]?.state ?? .quiet != next[$0.id]?.state ?? .quiet } }
                if turned { due[.items(host)] = 0 }
            }
            applyStates()
            return true
        }
    }

    private func applyStates() {
        var next = bots
        for i in next.indices {
            let states = next[i].chats.map { agents[$0.id]?.state ?? .quiet }
            next[i].working = states.contains(.working)
            next[i].blocked = states.contains(.waiting)
            next[i].away = next[i].host.map { links[$0.on] == .away } ?? false
        }
        if next != bots { bots = next }
        changed()
    }

    private func keep(chats: [ChatRecord], in bot: inout Bot) {
        bot.chats = chats
        if bot.chat == nil || !chats.contains(where: { $0.id == bot.chat }) { bot.chat = chats.first?.id }
    }

    private func eachBot(on host: String?, _ command: (String) throws -> OrcaCommand, keep: (inout Bot, [String: Any]) -> Void) async -> Bool {
        var fine = true
        for bot in bots where bot.host?.on == host {
            guard reachable(host) else { return false }
            guard let command = try? command(bot.name) else { continue }
            switch await runner.run(command) {
            case .success(let result):
                guard let at = bots.firstIndex(where: { $0.id == bot.id }) else { continue }
                var next = bots[at]
                keep(&next, result)
                if next != bots[at] { bots[at] = next }
            case .failure(let failure):
                note(failure, on: host)
                fine = false
            }
        }
        applyStates()
        if let openBot { look(at: openBot) }
        return fine
    }

    private func readTalk(_ chat: ChatRef) async -> Bool {
        guard let command = try? Commands.read(chat: chat) else { return false }
        switch await runner.run(command) {
        case .success(let result):
            let history = (readings[chat]?.history ?? History()).joined(with: Records.entries(result), limited: result["limited"] as? Bool == true)
            let talk = Records.talk(history, working: result["state"] as? String == "working", mailLabel: words.mail)
            let next = Reading(talk: talk, failure: nil, history: history)
            if readings[chat] != next { readings[chat] = next }
            outbox.reconcile(chat: chat, mine: mine(in: chat), working: talk.working)
            return true
        case .failure(let failure):
            readings[chat, default: Reading()].failure = failure.code
            note(failure, on: chat.host)
            return false
        }
    }
}

final class Avatars: @unchecked Sendable {
    private let root: URL

    init(root: URL = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".orca/bots")) { self.root = root }

    func load(for ids: [String]) async -> [String: NSImage?] {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .utility).async { done.resume(returning: self.read(Set(ids))) }
        }
    }

    private func read(_ ids: Set<String>) -> [String: NSImage?] {
        var found: [String: NSImage?] = [:]
        let folders = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        for folder in folders {
            guard let data = small(folder.appending(path: "bot.json"), limit: 65536),
                  let info = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let id = info["id"] as? String, ids.contains(id),
                  (info["avatar"] as? String)?.hasPrefix("upload:") == true,
                  let picture = small(folder.appending(path: "avatar.png"), limit: 8 * 1024 * 1024) else { continue }
            found[id] = Self.shrink(picture)
        }
        return found
    }

    private func small(_ url: URL, limit: Int) -> Data? {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= limit else { return nil }
        return try? Data(contentsOf: url)
    }

    static func shrink(_ data: Data) -> NSImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 128,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: 64, height: 64))
    }
}

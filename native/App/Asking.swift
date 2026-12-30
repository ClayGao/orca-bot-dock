import Foundation

struct Inquiry: Equatable {
    var question: Question?
    var failed = false
    var fresh = false
}

extension Store {
    func asks(for bot: Bot) -> [Ask] {
        let own = bot.chat.flatMap { readings[$0]?.talk?.ask }
        return (own.map { [$0] } ?? []) + bot.asks
    }

    func place(for bot: Bot) -> Int {
        let asks = asks(for: bot)
        if let key = shown[bot.id], let at = asks.firstIndex(where: { $0.key == key }) { return at }
        if let first = asks.first, first.kind != .item { return 0 }
        return asks.firstIndex { !$0.done && $0.chat == bot.chat } ?? asks.firstIndex { !$0.done } ?? 0
    }

    func ask(for bot: Bot) -> Ask? {
        let asks = asks(for: bot)
        let at = place(for: bot)
        return asks.indices.contains(at) ? asks[at] : nil
    }

    func turn(_ by: Int, for id: String) {
        guard let bot = bot(id), steady() else { return }
        let asks = asks(for: bot)
        let next = place(for: bot) + by
        guard asks.indices.contains(next) else { return }
        shown[id] = asks[next].key
        moved()
        look(at: id)
    }

    func fold(_ id: String) {
        if folded.remove(id) == nil { folded.insert(id) }
        moved()
    }

    func obstacle(_ question: Question) -> Obstacle? { answers.obstacle(question) }

    func picks(for question: Question) -> [Pick] {
        let kept = picks[question.key] ?? []
        return kept.count == question.decisions.count ? kept : question.decisions.map { _ in Pick() }
    }

    func step(for question: Question) -> Int { min(steps[question.key] ?? 0, max(0, question.decisions.count - 1)) }

    func go(to step: Int, in question: Question) {
        guard steady(), question.decisions.indices.contains(step) else { return }
        steps[question.key] = step
        moved()
    }

    func isLone(_ question: Question) -> Bool { question.decisions.count == 1 && !question.decisions[0].multi }

    func choose(_ option: Int, at step: Int, in question: Question) {
        guard steady(), canAnswer(question), question.decisions.indices.contains(step), question.decisions[step].options.indices.contains(option) else { return }
        var all = picks(for: question)
        if question.decisions[step].multi {
            if all[step].options.remove(option) == nil { all[step].options.insert(option) }
        } else {
            all[step].options = [option]
            all[step].typing = false
        }
        picks[question.key] = all
        if isLone(question) { submit(question) }
    }

    func typeOther(_ on: Bool, at step: Int, in question: Question) {
        guard question.decisions.indices.contains(step), canAnswer(question) else { return }
        var all = picks(for: question)
        guard all[step].typing != on else { return }
        all[step].typing = on
        if on, !question.decisions[step].multi { all[step].options = [] }
        picks[question.key] = all
    }

    func write(_ text: String, at step: Int, in question: Question) {
        guard question.decisions.indices.contains(step) else { return }
        var all = picks(for: question)
        all[step].other = text
        all[step].typing = all[step].typing || question.decisions[step].options.isEmpty
        picks[question.key] = all
    }

    func canAnswer(_ question: Question) -> Bool {
        guard obstacle(question) == nil, bots.first(where: { $0.host?.on == question.key.host })?.away != true else { return false }
        switch replies[question.key]?.state {
        case nil, .failed: return true
        default: return false
        }
    }

    func isReady(_ question: Question) -> Bool {
        let all = picks(for: question)
        return canAnswer(question) && AnswerText.fits(question.decisions, all) && Commands.isSendable(AnswerText.make(question, all))
    }

    func submit(_ question: Question) {
        guard steady(), isReady(question), let task = answers.press(question, picks(for: question)) else { return }
        for bot in bots where bot.asks.contains(where: { $0.key == question.key }) { shown[bot.id] = question.key }
        moved()
        settle(question, after: task)
    }

    func hasOther(_ bot: Bot) -> Bool { bot.asks.contains { !$0.done && $0.key != shown[bot.id] } }

    func skip(_ id: String) {
        guard steady(), let key = bot(id)?.asks.first(where: { !$0.done && $0.key != shown[id] })?.key else { return }
        shown[id] = key
        moved()
        look(at: id)
    }

    func cancelAnswer(_ key: AskKey) {
        guard steady() else { return }
        answers.cancel(key)
        moved()
    }

    func retryAnswer(_ key: AskKey) {
        guard steady(), let question = replies[key]?.question, let task = answers.retry(key) else { return }
        moved()
        settle(question, after: task)
    }

    func dismissAnswer(_ key: AskKey) {
        answers.dismiss(key)
        for at in bots.indices { bots[at].asks.removeAll { $0.key == key } }
        changed()
    }

    private func settle(_ question: Question, after task: Task<Void, Never>) {
        Task { [weak self] in
            await task.value
            self?.answered(question)
        }
    }

    func look(at id: String, again: Bool = false) {
        guard let bot = bot(id), !bot.away, !folded.contains(id), let ask = ask(for: bot), let key = ask.key, !looking.contains(key) else { return }
        if replies[key].map({ $0.going || $0.state == .late }) == true { return }
        if !again, let at = looked[key], uptime - at < Tuning.answerReuse || inquiries[key]?.question != nil && !stale(key) { return }
        looking.insert(key)
        Task { [weak self] in
            guard let result = await self?.answers.read(key), let self else { return }
            self.looking.remove(key)
            self.looked[key] = self.uptime
            self.learn(key, result)
        }
    }

    private func stale(_ key: AskKey) -> Bool { looked[key].map { $0 < openedAt } ?? true }

    private func learn(_ key: AskKey, _ result: Result<QuestionNow, CallFailure>) {
        switch result {
        case .failure(let failure):
            if inquiries[key]?.question == nil { inquiries[key] = Inquiry(question: nil, failed: true) }
            refused(failure, on: key.host)
        case .success(.answered):
            guard replies[key] == nil else { return }
            for at in bots.indices { bots[at].asks.removeAll { $0.key == key } }
            changed()
        case .success(.open(let question)):
            if question.key == key {
                if inquiries[key]?.question != question { show(question) }
            } else {
                replace(key, question)
            }
        }
    }

    private func show(_ question: Question) {
        let fresh = inquiries[question.key]?.fresh ?? false
        inquiries[question.key] = Inquiry(question: question, fresh: fresh)
        moved()
    }

    func replace(_ old: AskKey, _ question: Question, stopped: Bool = false) {
        inquiries[old] = nil
        inquiries[question.key] = Inquiry(question: question, fresh: stopped)
        picks[old] = nil
        steps[old] = nil
        looked[question.key] = uptime
        for at in bots.indices {
            guard let spot = bots[at].asks.firstIndex(where: { $0.key == old }) else { continue }
            var next = bots[at].asks[spot]
            next.key = question.key
            next.text = question.decisions.first?.prompt ?? question.background
            next.more = max(0, question.decisions.count - 1)
            next.chat = question.chat
            next.done = false
            bots[at].asks[spot] = next
            var seen: Set<AskKey> = []
            bots[at].asks.removeAll { ask in ask.key.map { !seen.insert($0).inserted } ?? false }
            if shown[bots[at].id] == nil || shown[bots[at].id] == old { shown[bots[at].id] = question.key }
        }
        moved()
        changed()
    }

    func kept(_ fresh: [Ask], in bot: Bot) -> [Ask] {
        var next = fresh
        for (at, ask) in bot.asks.enumerated() {
            guard let key = ask.key, let reply = replies[key], !next.contains(where: { $0.key == key }) else { continue }
            if case .sent = reply.state { continue }
            next.insert(ask, at: min(at, next.count))
        }
        return next.map { ask in
            var ask = ask
            if let state = ask.key.flatMap({ replies[$0] })?.state, case .sent = state { ask.done = true } else { ask.done = false }
            return ask
        }
    }

    func applyReplies() {
        replies = answers.replies
        var next = bots
        for at in next.indices {
            next[at].asks = kept(next[at].asks, in: next[at])
            next[at].sending = next[at].asks.contains { $0.key.flatMap { replies[$0] }?.going == true }
        }
        if next != bots { bots = next }
        changed()
    }

    func showAsk(number: Int, for id: String) -> Bool {
        guard let key = bot(id)?.asks.first(where: { $0.number == number })?.key else { return false }
        shown[id] = key
        folded.remove(id)
        moved()
        look(at: id)
        return true
    }

    func peek(at number: Int, on host: String?) {
        peek = Peek(number: number, host: host)
        guard let command = try? Commands.item(number: number, on: host) else { return }
        Task {
            let result = await fetch(command)
            guard peek?.number == number, peek?.host == host else { return }
            if case .success(let found) = result, let info = Records.item(found) { peek?.info = info } else { peek?.failed = true }
        }
    }

    func openInOrca(_ id: String) {
        guard let bot = bot(id), !bot.away else { return }
        let ask = ask(for: bot)
        if bot.host != nil {
            guard let link = Links.bot(bot.raw, item: ask?.number) else { return }
            onOpenLink(link)
            onOpenInOrca()
            return
        }
        guard let chat = ask?.chat ?? bot.chat, let command = try? Commands.open(chat: chat, bot: bot.name) else { return }
        Task {
            await run(command)
            onOpenInOrca()
        }
    }
}

extension Store {
    static let pageOfLines = 16

    func start(of talk: Talk, in chat: ChatRef?) -> Int {
        let wanted = Self.pageOfLines + (chat.flatMap { earlier[$0] } ?? 0)
        var said = 0
        for at in talk.lines.indices.reversed() {
            if case .tools = talk.lines[at] { continue }
            said += 1
            if said == wanted { return at }
        }
        return 0
    }

    func showEarlier(in chat: ChatRef?) {
        if let chat { earlier[chat, default: 0] += Self.pageOfLines }
    }
}

import Foundation

enum ReplyState: Equatable {
    case holding(Int)
    case sending
    case sent(queued: Bool)
    case unsure(canRetry: Bool)
    case failed(String)
    case late
}

struct Reply: Equatable {
    var question: Question
    var picks: [Pick]
    var state: ReplyState
    var requestID: String?
    var turn = 0

    var said: [String] { AnswerText.said(question.decisions, picks) }
    var going: Bool {
        switch state {
        case .holding, .sending: true
        default: false
        }
    }
}

@MainActor
final class Answers {
    private let wire: Wire
    private let runner: OrcaRunning
    private var closed = false
    private var turns = 0
    private(set) var replies: [AskKey: Reply] = [:]
    var hold: Duration
    var changed: () -> Void = {}
    var learned: (AskKey, Question) -> Void = { _, _ in }
    var chatIsClosed: (ChatRef) -> Bool = { _ in false }

    init(runner: OrcaRunning, hold: Duration = .seconds(Tuning.answerHold)) {
        self.runner = runner
        self.hold = hold
        wire = Wire(runner: runner)
    }

    func obstacle(_ question: Question) -> Obstacle? {
        question.obstacle ?? (question.chat.map(chatIsClosed) == true ? .closed : nil)
    }

    @discardableResult
    func press(_ question: Question, _ picks: [Pick]) -> Task<Void, Never>? {
        guard !closed, isFree(question.key), obstacle(question) == nil, AnswerText.fits(question.decisions, picks), Commands.isSendable(AnswerText.make(question, picks)) else { return nil }
        turns += 1
        let turn = turns
        replies[question.key] = Reply(question: question, picks: picks, state: .holding(Tuning.answerHold), turn: turn)
        trim()
        changed()
        return Task { [weak self, hold] in
            for left in stride(from: Tuning.answerHold, to: 0, by: -1) {
                guard let self, self.isHolding(question.key, turn) else { return }
                if left < Tuning.answerHold { self.set(question.key, .holding(left)) }
                try? await Task.sleep(for: hold / Tuning.answerHold)
            }
            guard let self, self.isHolding(question.key, turn) else { return }
            self.set(question.key, .sending)
            await self.deliver(question.key)
        }
    }

    func cancel(_ key: AskKey) {
        guard case .holding = replies[key]?.state else { return }
        replies[key] = nil
        changed()
    }

    @discardableResult
    func retry(_ key: AskKey) -> Task<Void, Never>? {
        guard !closed, case .unsure(canRetry: true) = replies[key]?.state, replies[key]?.requestID != nil else { return nil }
        set(key, .sending)
        return Task { await deliver(key) }
    }

    func dismiss(_ key: AskKey) {
        guard replies[key]?.state == .late else { return }
        replies[key] = nil
        changed()
    }

    func quit() {
        closed = true
        replies = replies.filter { if case .holding = $1.state { false } else { true } }
    }

    private func isFree(_ key: AskKey) -> Bool {
        switch replies[key]?.state {
        case nil, .failed: true
        default: false
        }
    }

    private func isHolding(_ key: AskKey, _ turn: Int) -> Bool {
        guard !closed, let reply = replies[key], reply.turn == turn, case .holding = reply.state else { return false }
        return true
    }

    private func set(_ key: AskKey, _ state: ReplyState, requestID: String? = nil) {
        guard replies[key] != nil else { return }
        replies[key]?.state = state
        if let requestID { replies[key]?.requestID = requestID }
        changed()
    }

    private func trim() {
        for (key, reply) in replies.sorted(by: { $0.value.turn < $1.value.turn }) where replies.count > 200 {
            if case .sent = reply.state { replies[key] = nil }
        }
    }

    private func deliver(_ key: AskKey) async {
        guard let reply = replies[key], let chat = reply.question.chat else { return }
        let again = reply.requestID != nil
        switch await read(key) {
        case .failure(let failure):
            return set(key, again ? .unsure(canRetry: true) : .failed(failure.code))
        case .success(.answered):
            return set(key, .late)
        case .success(.open(let now)):
            guard now == reply.question else {
                replies[key] = nil
                learned(key, now)
                return changed()
            }
            guard obstacle(now) == nil else { return set(key, again ? .unsure(canRetry: true) : .failed("closed")) }
        }
        let out = await wire.deliver(AnswerText.make(reply.question, reply.picks), to: chat, retry: reply.requestID, stopped: { [weak self] in self?.closed != false })
        switch out.delivery {
        case .sending: set(key, .failed("refused"))
        case .sent(let queued): set(key, .sent(queued: queued))
        case .unsure(let canRetry): set(key, .unsure(canRetry: canRetry), requestID: out.requestID)
        case .failed(let code): set(key, again ? .unsure(canRetry: true) : .failed(code))
        }
    }

    func read(_ key: AskKey) async -> Result<QuestionNow, CallFailure> {
        let number = Int(key.event.dropFirst()) ?? 0
        let start = number > 1 ? "e\(number - 1)" : nil
        let first = await pages(key, from: start)
        if start != nil, case .failure(let failure) = first, failure.code == "unread" { return await pages(key, from: nil) }
        return first
    }

    private func pages(_ key: AskKey, from start: String?) async -> Result<QuestionNow, CallFailure> {
        var after = start
        var events: [Any] = []
        for _ in 0..<60 {
            guard let command = try? Commands.item(key.uid, after: after, on: key.host) else { return .failure(CallFailure(code: "refused")) }
            switch await runner.run(command) {
            case .failure(let failure): return .failure(failure)
            case .success(var result):
                events += result["events"] as? [Any] ?? []
                let next = result["nextCursor"] as? String
                let open = (result["item"] as? [String: Any])?["status"] as? String == "needs_you"
                if open, let next, Commands.isEvent(next), next != after {
                    after = next
                    continue
                }
                result["events"] = events
                return Records.question(result, on: key.host).map { .success($0) } ?? .failure(CallFailure(code: "unread"))
            }
        }
        return .failure(CallFailure(code: "too_many_events"))
    }
}

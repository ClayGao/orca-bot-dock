import Foundation

enum Delivery: Equatable {
    case sending
    case sent(queued: Bool)
    case failed(String)
    case unsure(canRetry: Bool)
}

struct Wire {
    let runner: OrcaRunning

    func deliver(_ text: String, to chat: ChatRef, retry: String?, now: Bool = false, agent: @MainActor () -> String? = { nil }, stopped: @MainActor () -> Bool = { false }) async -> (delivery: Delivery, requestID: String?) {
        var queued = false
        var reader: String?
        if retry == nil {
            guard let look = try? Commands.read(chat: chat) else { return (.failed("refused"), nil) }
            switch await runner.run(look) {
            case .failure(let failure):
                return (.failed(failure.code), nil)
            case .success(let result):
                let talk = Records.talk(result, mailLabel: "")
                if talk.ask != nil { return (.failed("asking"), nil) }
                queued = talk.working
                reader = result["agent"] as? String
            }
        }
        guard await !stopped() else { return (.failed("stopped"), nil) }
        let listed = await agent()
        guard let command = try? Commands.send(chat: chat, text: text, retry: retry, now: now, agent: retry != nil || reader == listed ? listed : nil) else {
            return retry == nil ? (.failed("refused"), nil) : (.unsure(canRetry: true), retry)
        }
        switch await runner.run(command) {
        case .success(let result) where result["status"] as? String == "accepted":
            let place = (result["receipt"] as? [String: Any])?["delivery"] as? String
            return (.sent(queued: place.map { $0 == "admitted_queued" } ?? queued), nil)
        case .success:
            return (.unsure(canRetry: retry != nil), retry)
        case .failure(let failure):
            let request = failure.requestID ?? retry
            return request != nil || failure.mayHaveRun ? (.unsure(canRetry: request != nil), request) : (.failed(failure.code), nil)
        }
    }
}

struct Outgoing: Equatable, Identifiable {
    let id: UUID
    let chat: ChatRef
    let text: String
    var now = false
    var delivery = Delivery.sending
    var requestID: String?
    var seenBefore = 0
    var settledAt: Date?
}

@MainActor
final class Outbox {
    private let wire: Wire
    private(set) var letters: [Outgoing] = []
    var changed: () -> Void = {}
    var agent: (ChatRef) -> String? = { _ in nil }

    init(runner: OrcaRunning) { wire = Wire(runner: runner) }

    func letters(for chat: ChatRef) -> [Outgoing] { letters.filter { $0.chat == chat } }

    func isSending(to chat: ChatRef) -> Bool { letters.contains { $0.chat == chat && $0.delivery == .sending } }

    @discardableResult
    func send(_ raw: String, to chat: ChatRef, seenBefore: Int = 0, now: Bool = false, id: UUID = UUID()) -> Task<Void, Never>? {
        let text = Commands.tidy(raw)
        guard Commands.isSendable(text, to: now ? nil : agent(chat)), Commands.isChat(chat) else { return nil }
        guard !isSending(to: chat), !letters.contains(where: { $0.id == id }) else { return nil }
        letters.append(Outgoing(id: id, chat: chat, text: text, now: now, seenBefore: seenBefore))
        changed()
        return Task { await self.deliver(id) }
    }

    @discardableResult
    func retry(_ id: UUID) -> Task<Void, Never>? {
        guard let at = letters.firstIndex(where: { $0.id == id }), !isSending(to: letters[at].chat) else { return nil }
        switch letters[at].delivery {
        case .failed, .unsure(canRetry: true): break
        default: return nil
        }
        letters[at].delivery = .sending
        changed()
        return Task { await self.deliver(id) }
    }

    func drop(_ id: UUID) {
        letters.removeAll { $0.id == id && $0.delivery != .sending }
        changed()
    }

    func reconcile(chat: ChatRef, mine: [String], working: Bool = false, now: Date = Date()) {
        let before = letters.count
        if working { for at in letters.indices where letters[at].chat == chat && letters[at].delivery == .sent(queued: true) { letters[at].settledAt = now } }
        var used: [String: Int] = [:]
        letters.removeAll { letter in
            guard letter.chat == chat, letter.delivery != .sending else { return false }
            let known = mine.filter { Commands.tidy($0) == letter.text }.count
            let already = letter.seenBefore + used[letter.text, default: 0]
            if case .failed = letter.delivery { return false }
            if case .sent = letter.delivery, let at = letter.settledAt, now.timeIntervalSince(at) > 120 { return true }
            guard known > already else { return false }
            used[letter.text, default: 0] += 1
            return true
        }
        if letters.count != before { changed() }
    }

    private func settle(_ id: UUID, _ delivery: Delivery, requestID: String? = nil) {
        guard let at = letters.firstIndex(where: { $0.id == id }) else { return }
        letters[at].delivery = delivery
        letters[at].settledAt = Date()
        if let requestID { letters[at].requestID = requestID }
        changed()
    }

    private func deliver(_ id: UUID) async {
        guard let letter = letters.first(where: { $0.id == id }) else { return }
        let out = await wire.deliver(letter.text, to: letter.chat, retry: letter.requestID, now: letter.now, agent: { self.agent(letter.chat) })
        settle(id, out.delivery, requestID: out.requestID)
    }
}

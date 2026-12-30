import Foundation

enum Delivery: Equatable {
    case sending
    case sent(queued: Bool)
    case failed(String)
    case unsure(canRetry: Bool)
}

struct Outgoing: Equatable, Identifiable {
    let id: UUID
    let chat: ChatRef
    let text: String
    var delivery = Delivery.sending
    var requestID: String?
    var seenBefore = 0
    var settledAt: Date?
}

@MainActor
final class Outbox {
    private let runner: OrcaRunning
    private(set) var letters: [Outgoing] = []
    var changed: () -> Void = {}

    init(runner: OrcaRunning) { self.runner = runner }

    func letters(for chat: ChatRef) -> [Outgoing] { letters.filter { $0.chat == chat } }

    func isSending(to chat: ChatRef) -> Bool { letters.contains { $0.chat == chat && $0.delivery == .sending } }

    @discardableResult
    func send(_ raw: String, to chat: ChatRef, seenBefore: Int = 0, id: UUID = UUID()) -> Task<Void, Never>? {
        let text = Commands.tidy(raw)
        guard Commands.isSendable(text), Commands.isChat(chat) else { return nil }
        guard !isSending(to: chat), !letters.contains(where: { $0.id == id }) else { return nil }
        letters.append(Outgoing(id: id, chat: chat, text: text, seenBefore: seenBefore))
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

    func reconcile(chat: ChatRef, mine: [String], now: Date = Date()) {
        let before = letters.count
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
        var queued = false
        if letter.requestID == nil {
            guard let look = try? Commands.read(chat: letter.chat) else { return settle(id, .failed("refused")) }
            switch await runner.run(look) {
            case .failure(let failure):
                return settle(id, .failed(failure.code))
            case .success(let result):
                let talk = Records.talk(result, mailLabel: "")
                if talk.ask != nil { return settle(id, .failed("asking")) }
                queued = talk.working
            }
        }
        guard let command = try? Commands.send(chat: letter.chat, text: letter.text, retry: letter.requestID) else {
            return settle(id, .failed("refused"))
        }
        switch await runner.run(command) {
        case .success(let result) where result["status"] as? String == "accepted":
            settle(id, .sent(queued: queued))
        case .success:
            settle(id, .unsure(canRetry: letter.requestID != nil), requestID: letter.requestID)
        case .failure(let failure):
            let request = failure.requestID ?? letter.requestID
            if request != nil || failure.mayHaveRun {
                settle(id, .unsure(canRetry: request != nil), requestID: request)
            } else {
                settle(id, .failed(failure.code))
            }
        }
    }
}

import Foundation

struct AskKey: Hashable {
    let host: String?
    let uid: String
    let event: String

    init(uid: String, event: String, on host: String? = nil) {
        self.uid = uid
        self.event = event
        self.host = host
    }

    init?(_ item: [String: Any], on host: String?) {
        guard let uid = item["uid"] as? String, Commands.isID(uid),
              let event = (item["question"] as? [String: Any])?["eventId"] as? String, Commands.isEvent(event) else { return nil }
        self.init(uid: uid, event: event, on: host)
    }

    func sameItem(as other: AskKey) -> Bool { uid == other.uid && host == other.host }
}

struct Choice: Equatable {
    var label: String
    var detail = ""
}

struct Decision: Equatable {
    var prompt: String
    var options: [Choice] = []
    var recommended: Int?
    var multi = false
}

struct Pick: Equatable {
    var options: Set<Int> = []
    var other = ""
    var typing = false

    var typed: String { typing ? other.trimmingCharacters(in: .whitespacesAndNewlines) : "" }
}

enum Obstacle: Equatable {
    case prose, unusual, noChat, moved, closed
}

struct Question: Equatable {
    var key: AskKey
    var number: Int
    var title = ""
    var chat: ChatRef?
    var moved = false
    var background = ""
    var decisions: [Decision] = []
    var plain = true

    var obstacle: Obstacle? {
        if decisions.isEmpty { return .prose }
        if !plain { return .unusual }
        guard let chat, Commands.isChat(chat), chat.host == key.host else { return .noChat }
        return moved ? .moved : nil
    }
}

enum QuestionNow: Equatable {
    case open(Question)
    case answered
}

enum AnswerText {
    static let longestTyped = 2000

    static func fits(_ decision: Decision, _ pick: Pick) -> Bool {
        guard pick.typed.utf16.count <= longestTyped, pick.options.allSatisfy(decision.options.indices.contains) else { return false }
        let count = pick.options.count + (pick.typed.isEmpty ? 0 : 1)
        return decision.multi ? count > 0 : count == 1
    }

    static func fits(_ decisions: [Decision], _ picks: [Pick]) -> Bool {
        !decisions.isEmpty && decisions.count == picks.count && zip(decisions, picks).allSatisfy { fits($0, $1) }
    }

    static func said(_ decisions: [Decision], _ picks: [Pick]) -> [String] {
        zip(decisions, picks).map { decision, pick in
            (pick.options.sorted().map { decision.options[$0].label } + (pick.typed.isEmpty ? [] : [pick.typed])).joined(separator: ", ")
        }
    }

    static func make(_ question: Question, _ picks: [Pick]) -> String {
        let count = question.decisions.count
        return zip(said(question.decisions, picks), question.decisions).enumerated().map { at, one in
            let which = count > 1 ? "question \(at + 1) of \(count)" : "question"
            let prompt = one.1.prompt.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return "\(one.0)\n(Answer to item #\(question.number), \(which): \(prompt))"
        }.joined(separator: "\n\n")
    }
}

extension Records {
    static let mostDecisions = 10
    static let mostOptions = 12

    static func withoutPaths(_ text: String) -> String {
        text.replacingOccurrences(of: #"[ \t]*@"(?:~?/|[A-Za-z]:\\)[^"\n]*""#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func question(_ result: [String: Any], on host: String?) -> QuestionNow? {
        guard let item = result["item"] as? [String: Any] else { return nil }
        guard item["status"] as? String == "needs_you" else { return .answered }
        guard let key = AskKey(item, on: host), let number = Self.number(item["number"]) else { return nil }
        let events = rows(result["events"])
        guard let asked = events.first(where: { $0["id"] as? String == key.event }), let actor = asked["actor"] as? [String: Any], actor["kind"] as? String == "bot" else { return nil }
        let taken = events.contains { event in
            (event["actor"] as? [String: Any])?["kind"] as? String == "owner" && (event["data"] as? [String: Any])?["answers"] as? String == key.event
        }
        if taken { return .answered }
        let data = asked["data"] as? [String: Any] ?? [:]
        let chat = session(actor["chatId"], on: host)
        var question = Question(key: key, number: number, title: oneLine(item["title"], max: 80), chat: chat)
        question.moved = chat != session((item["chat"] as? [String: Any])?["id"], on: host)
        let ask = data["ask"] as? [String: Any]
        let raw = rows(ask?["questions"])
        guard let ask, !raw.isEmpty else {
            let text = (data["text"] as? String) ?? ((item["question"] as? [String: Any])?["text"] as? String)
            question.background = withoutPaths(clean(text, max: 100_000))
            return question.background.isEmpty ? nil : .open(question)
        }
        func exact(_ value: Any?) -> String {
            let text = value as? String ?? ""
            let seen = clean(text, max: 10_000)
            if seen != text || seen.isEmpty { question.plain = false }
            return seen
        }
        question.background = withoutPaths(clean(ask["context"], max: 100_000))
        question.decisions = raw.map { row in
            let options = rows(row["options"]).map { Choice(label: exact($0["label"]), detail: clean($0["detail"], max: 4000)) }
            if options.count > mostOptions { question.plain = false }
            let star = Self.number(row["recommended"]).flatMap { options.indices.contains($0) ? $0 : nil }
            return Decision(prompt: exact(row["prompt"]), options: options, recommended: star, multi: row["multi"] as? Bool == true)
        }
        if question.decisions.count > mostDecisions { question.plain = false }
        return .open(question)
    }
}

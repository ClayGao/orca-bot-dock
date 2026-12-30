import Foundation

struct Passage: Equatable {
    enum Kind { case user, bot, tool, asked, problem }
    var kind: Kind
    var text = ""
    var pending = false
    var state = ""

    func same(as old: Passage) -> Bool { kind == old.kind && (kind == .asked || text == old.text) }
    func grew(from old: Passage) -> Bool { kind == old.kind && (kind == .tool ? text == old.text : text.hasPrefix(old.text)) }
}

struct History: Equatable {
    static let most = 600
    var entries: [Passage] = []
    var cut = false

    func joined(with next: [Passage], limited: Bool) -> History {
        guard limited, !next.isEmpty, let last = entries.last else { return History(entries: next, cut: limited) }
        for start in entries.indices {
            let shared = entries.count - start
            guard shared <= next.count else { continue }
            var said = 0
            let fits = (0..<shared).allSatisfy { at in
                let old = entries[start + at]
                if old.kind != .tool { said += 1 }
                return at == shared - 1 ? next[at].grew(from: last) : next[at].same(as: old)
            }
            if fits, said > 0 || shared >= 8 {
                var all = entries[..<start].map { old in
                    var old = old
                    old.pending = false
                    return old
                } + next
                var cut = self.cut
                if all.count > Self.most {
                    all.removeFirst(all.count - Self.most)
                    cut = true
                }
                return History(entries: all, cut: cut)
            }
        }
        return History(entries: next, cut: true)
    }
}

struct ToolUse: Equatable {
    var name: String
    var count: Int
}

extension Records {
    static func toolName(_ value: Any?) -> String {
        let whole = oneLine(value, max: 80)
        guard whole.hasPrefix("mcp__") else { return whole }
        let parts = whole.components(separatedBy: "__")
        return parts.count > 2 ? parts[2...].joined(separator: " ").replacingOccurrences(of: "_", with: " ") : whole
    }

    static func entries(_ result: [String: Any]) -> [Passage] {
        rows(result["entries"]).flatMap { row -> [Passage] in
            let text = clean(row["text"], max: 60_000)
            switch row["kind"] as? String {
            case "message":
                let tools = rows(row["tools"]).map { Passage(kind: .tool, text: toolName($0["name"]), state: oneLine($0["state"], max: 20)) }
                switch row["role"] as? String {
                case "user": return (text.isEmpty ? [] : [Passage(kind: .user, text: text)]) + tools
                case "assistant": return (text.isEmpty || text == "NO_REPLY" ? [] : [Passage(kind: .bot, text: text)]) + tools
                default: return tools
                }
            case "tool":
                let name = toolName(row["name"])
                return name.isEmpty ? [] : [Passage(kind: .tool, text: name, state: oneLine(row["state"], max: 20))]
            case "question", "approval":
                return text.isEmpty ? [] : [Passage(kind: .asked, text: text, pending: row["pending"] as? Bool == true, state: row["kind"] as? String ?? "")]
            case "error":
                return text.isEmpty ? [] : [Passage(kind: .problem, text: text)]
            default:
                return []
            }
        }
    }

    static func talk(_ history: History, working: Bool, mailLabel: String) -> Talk {
        var talk = Talk()
        talk.working = working
        talk.cut = history.cut
        for entry in history.entries {
            switch entry.kind {
            case .user:
                let split = splitMail(entry.text)
                talk.lines += split.subjects.map { .mail($0.isEmpty ? mailLabel : $0) }
                if !split.rest.isEmpty { talk.lines.append(.mine(split.rest)) }
            case .bot:
                talk.lines.append(.bot(entry.text))
            case .problem:
                talk.lines.append(.problem(entry.text))
            case .asked:
                if entry.pending {
                    talk.ask = Ask(text: entry.text, more: 0, chat: nil, kind: entry.state == "approval" ? .approval : .question)
                } else {
                    talk.lines.append(.bot(entry.text))
                }
            case .tool:
                if case .tools(var uses)? = talk.lines.last {
                    if let at = uses.firstIndex(where: { $0.name == entry.text }) {
                        var use = uses.remove(at: at)
                        use.count += 1
                        uses.append(use)
                    } else {
                        uses.append(ToolUse(name: entry.text, count: 1))
                    }
                    talk.lines[talk.lines.count - 1] = .tools(uses)
                } else {
                    talk.lines.append(.tools([ToolUse(name: entry.text, count: 1)]))
                }
            }
        }
        return talk
    }
}

struct ItemInfo: Equatable {
    var number: Int
    var title: String
    var status: String
    var description: String
    var doneMeans: String
    var note: String
}

extension Records {
    static func item(_ result: [String: Any]) -> ItemInfo? {
        guard let item = result["item"] as? [String: Any], let number = number(item["number"]) else { return nil }
        let wait = (item["wait"] as? [String: Any])?["text"]
        let question = (item["question"] as? [String: Any])?["text"]
        let close = item["closeNote"] as? String ?? (item["closeNote"] as? [String: Any])?["text"] as? String
        let note = [clean(question, max: 20_000), clean(close, max: 20_000), clean(wait, max: 4000)].first { !$0.isEmpty } ?? ""
        return ItemInfo(number: number, title: oneLine(item["title"], max: 200), status: oneLine(item["status"], max: 24), description: withoutPaths(clean(item["description"], max: 60_000)), doneMeans: clean(item["doneMeans"], max: 8000), note: withoutPaths(note))
    }
}

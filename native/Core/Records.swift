import Foundation

enum BotState: Int, Comparable {
    case quiet, working, waiting
    static func < (a: BotState, b: BotState) -> Bool { a.rawValue < b.rawValue }
}

struct BotRecord: Equatable {
    var raw: String
    var name: String
    var host: Host?

    var id: String { host.map { "\(raw)@\($0.on)" } ?? raw }
}

struct ChatRecord: Equatable, Identifiable {
    var id: ChatRef
    var title: String
    var home: Bool
    var at: Double
}

struct Ask: Equatable {
    var text: String
    var more: Int
    var chat: ChatRef?
    var item: Bool
}

enum Line: Equatable {
    case mine(String)
    case bot(String)
    case mail(String)
    case problem(String)
}

struct Talk: Equatable {
    var lines: [Line] = []
    var working = false
    var ask: Ask?

    var speaking: Bool {
        guard working, case .bot? = lines.last else { return false }
        return true
    }
}

enum Records {
    private static func rows(_ value: Any?) -> [[String: Any]] { value as? [[String: Any]] ?? [] }

    static func clean(_ value: Any?, max: Int) -> String {
        guard let text = value as? String else { return "" }
        let flat = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").replacingOccurrences(of: "\t", with: "    ")
        let kept = String(String.UnicodeScalarView(flat.unicodeScalars.filter { !Commands.isHidden($0) }))
        let short = kept.count > max ? String(kept.prefix(max)) + "…" : kept
        return short.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func oneLine(_ value: Any?, max: Int) -> String {
        clean(value, max: max * 2).split(whereSeparator: \.isWhitespace).joined(separator: " ").prefixed(max)
    }

    static func session(_ value: Any?, on host: String?) -> ChatRef? {
        guard let text = value as? String else { return nil }
        let bare = text.hasPrefix("orca_session_id:") ? String(text.dropFirst(16)) : text
        return Commands.isID(bare) ? ChatRef(bare, on: host) : nil
    }

    static func bots(_ result: [String: Any]) -> [BotRecord] {
        var seen: Set<String> = []
        return rows(result["bots"]).compactMap { row in
            guard let id = row["id"] as? String, Commands.isID(id), let name = row["name"] as? String, Commands.isBotName(name) else { return nil }
            var record = BotRecord(raw: id, name: name)
            if let server = row["server"], !(server is NSNull) {
                guard let server = server as? [String: Any], let on = server["on"] as? String, Commands.isHost(on) else { return nil }
                let shown = oneLine(server["name"], max: 40)
                record.host = Host(on: on, name: shown.isEmpty ? on : shown)
            }
            return seen.insert(record.id).inserted ? record : nil
        }
    }

    static func unreachable(_ result: [String: Any]) -> Set<String> {
        Set(rows(result["unreachable"]).map { oneLine($0["name"], max: 40) }.filter { !$0.isEmpty })
    }

    static func chats(_ result: [String: Any], on host: String?) -> [ChatRecord] {
        rows(result["chats"]).compactMap { row in
            guard let id = session(row["id"], on: host), row["closed"] as? Bool != true else { return nil }
            return ChatRecord(id: id, title: oneLine(row["title"], max: 60), home: row["home"] as? Bool == true, at: (row["lastActivityAt"] as? NSNumber)?.doubleValue ?? 0)
        }
        .sorted { $0.home != $1.home ? $0.home : $0.at > $1.at }
    }

    static func agents(_ result: [String: Any], on host: String?) -> [ChatRef: BotState] {
        var states: [ChatRef: BotState] = [:]
        for row in rows(result["agents"]) {
            guard let id = session(row["orcaSessionId"], on: host) else { continue }
            let state: BotState = switch row["state"] as? String ?? "" {
            case "working": .working
            case "waiting", "blocked": .waiting
            default: .quiet
            }
            states[id] = max(state, states[id] ?? .quiet)
        }
        return states
    }

    static func asks(_ result: [String: Any], on host: String?) -> [Ask] {
        rows(result["items"]).compactMap { row in
            guard row["status"] as? String == "needs_you" else { return nil }
            let question = row["question"] as? [String: Any] ?? [:]
            let decisions = rows(question["decisions"]).map { clean($0["question"], max: 400) }.filter { !$0.isEmpty }
            let text = [decisions.first ?? "", clean(question["gist"], max: 400), clean(question["text"], max: 400), clean(row["title"], max: 200)].first { !$0.isEmpty }
            guard let text else { return nil }
            return Ask(text: text, more: max(0, decisions.count - 1), chat: session((row["chat"] as? [String: Any])?["id"], on: host), item: true)
        }
    }

    static func talk(_ result: [String: Any], mailLabel: String) -> Talk {
        var talk = Talk()
        talk.working = result["state"] as? String == "working"
        for row in rows(result["entries"]) {
            let text = clean(row["text"], max: 12000)
            switch row["kind"] as? String {
            case "message":
                switch row["role"] as? String {
                case "user":
                    let split = splitMail(text)
                    talk.lines += split.subjects.map { .mail($0.isEmpty ? mailLabel : $0) }
                    if !split.rest.isEmpty { talk.lines.append(.mine(split.rest)) }
                case "assistant":
                    if !text.isEmpty, text != "NO_REPLY" { talk.lines.append(.bot(text)) }
                default:
                    break
                }
            case "question", "approval":
                if row["pending"] as? Bool == true {
                    talk.ask = Ask(text: text, more: 0, chat: nil, item: false)
                } else if !text.isEmpty {
                    talk.lines.append(.bot(text))
                }
            case "error":
                if !text.isEmpty { talk.lines.append(.problem(text)) }
            default:
                break
            }
        }
        return talk
    }

    static func splitMail(_ text: String) -> (subjects: [String], rest: String) {
        let head = #"\A\s*─{2,} From: [^\n]*─{2,}[ \t]*\n"#
        let end = #"(?m)^─{20,}[ \t]*$"#
        var subjects: [String] = []
        var rest = text
        while let start = rest.range(of: head, options: .regularExpression) {
            let inside = rest[start.upperBound...]
            let stop = inside.range(of: end, options: .regularExpression)
            let letter = inside[..<(stop?.lowerBound ?? inside.endIndex)]
            let subject = letter.split(separator: "\n").first { $0.hasPrefix("Subject: ") }
            subjects.append(oneLine(subject.map { String($0.dropFirst(9)) }, max: 90))
            rest = stop.map { String(inside[$0.upperBound...]) } ?? ""
        }
        if !subjects.isEmpty {
            rest = rest.replacingOccurrences(of: #"\A(?:\s*\[(?:Agent mail\.|Orca:) [^\n]*\])+"#, with: "", options: .regularExpression)
        }
        return (subjects, rest.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func pluginStatus(_ result: [String: Any], key: String) -> String? {
        rows(result["plugins"]).first { $0["pluginKey"] as? String == key }?["status"] as? String
    }
}

extension String {
    func prefixed(_ max: Int) -> String { count > max ? String(prefix(max - 1)) + "…" : self }
}

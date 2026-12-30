import Foundation

enum Block: Equatable {
    case paragraph(String)
    case heading(Int, String)
    case item(depth: Int, marker: String, text: String)
    case code(String)
    case quote(String)
    case table([[String]])
    case rule
}

enum Markdown {
    static func blocks(_ source: String) -> [Block] {
        var out: [Block] = []
        var prose: [String] = []
        let lines = source.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var i = 0

        func flush() {
            if !prose.isEmpty { out.append(.paragraph(prose.joined(separator: "\n"))) }
            prose = []
        }

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let fence = fenceMark(trimmed) {
                flush()
                var body: [String] = []
                i += 1
                while i < lines.count, !closes(lines[i], fence) {
                    body.append(lines[i])
                    i += 1
                }
                i += 1
                while body.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { body.removeLast() }
                if !body.isEmpty { out.append(.code(body.joined(separator: "\n"))) }
                continue
            }
            if trimmed.isEmpty {
                flush()
            } else if let (level, text) = heading(trimmed) {
                flush()
                out.append(.heading(level, text))
            } else if isRule(trimmed) {
                flush()
                out.append(.rule)
            } else if trimmed.hasPrefix(">") {
                flush()
                var quoted: [String] = []
                while i < lines.count {
                    let next = lines[i].trimmingCharacters(in: .whitespaces)
                    guard next.hasPrefix(">") else { break }
                    quoted.append(String(next.drop(while: { $0 == ">" || $0 == " " })))
                    i += 1
                }
                out.append(.quote(quoted.joined(separator: "\n")))
                continue
            } else if trimmed.contains("|"), i + 1 < lines.count, isTableRule(lines[i + 1]) {
                flush()
                var rows = [cells(trimmed)]
                i += 2
                while i < lines.count, lines[i].contains("|"), !lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                    rows.append(cells(lines[i].trimmingCharacters(in: .whitespaces)))
                    i += 1
                }
                let width = rows[0].count
                out.append(.table(rows.map { Array(($0 + Array(repeating: "", count: width)).prefix(width)) }))
                continue
            } else if let item = item(line) {
                flush()
                out.append(item)
            } else if case .item(let depth, let marker, let text)? = out.last, prose.isEmpty, line.hasPrefix("  "), i > 0, !lines[i - 1].trimmingCharacters(in: .whitespaces).isEmpty {
                out[out.count - 1] = .item(depth: depth, marker: marker, text: text + "\n" + trimmed)
            } else {
                prose.append(trimmed)
            }
            i += 1
        }
        flush()
        return out
    }

    private static func fenceMark(_ line: String) -> String? {
        for mark in ["```", "~~~"] where line.hasPrefix(mark) { return mark }
        return nil
    }

    private static func closes(_ line: String, _ fence: String) -> Bool {
        let bare = line.trimmingCharacters(in: .whitespaces)
        return bare.hasPrefix(fence) && bare.allSatisfy { $0 == fence.first }
    }

    private static func heading(_ line: String) -> (Int, String)? {
        let level = line.prefix(while: { $0 == "#" }).count
        guard (1...6).contains(level) else { return nil }
        let rest = line.dropFirst(level)
        guard rest.first == " " else { return nil }
        let text = rest.trimmingCharacters(in: CharacterSet(charactersIn: " #"))
        return text.isEmpty ? nil : (level, text)
    }

    private static func isRule(_ line: String) -> Bool {
        let bare = line.filter { $0 != " " }
        guard bare.count >= 3, let mark = bare.first, "-*_".contains(mark) else { return false }
        return bare.allSatisfy { $0 == mark }
    }

    private static func isTableRule(_ line: String) -> Bool {
        let bare = line.trimmingCharacters(in: .whitespaces)
        return bare.contains("-") && bare.contains("|") && bare.allSatisfy { "|-: ".contains($0) }
    }

    private static func cells(_ line: String) -> [String] {
        var row = line
        if row.hasPrefix("|") { row.removeFirst() }
        if row.hasSuffix("|") { row.removeLast() }
        return row.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func item(_ line: String) -> Block? {
        let expanded = line.replacingOccurrences(of: "\t", with: "    ")
        let indent = expanded.prefix(while: { $0 == " " }).count
        let rest = expanded.dropFirst(indent)
        guard let first = rest.first else { return nil }
        var marker = ""
        var text = ""
        if "-*+•".contains(first), rest.dropFirst().first == " " {
            marker = "•"
            text = String(rest.dropFirst(2))
        } else {
            let digits = rest.prefix(while: { $0.isASCII && $0.isNumber })
            guard (1...3).contains(digits.count) else { return nil }
            let after = rest.dropFirst(digits.count)
            guard let dot = after.first, ".)".contains(dot), after.dropFirst().first == " " else { return nil }
            marker = "\(digits)."
            text = String(after.dropFirst(2))
        }
        text = text.trimmingCharacters(in: .whitespaces)
        for (box, mark) in [("[ ] ", "☐"), ("[x] ", "☑"), ("[X] ", "☑")] where text.hasPrefix(box) {
            marker = mark
            text = String(text.dropFirst(box.count))
        }
        return .item(depth: min(3, indent / 2), marker: marker, text: text)
    }

    static func inline(_ source: String) -> AttributedString {
        let text = closeOpenMarks(dropImages(source))
        let options = AttributedString.MarkdownParsingOptions(allowsExtendedAttributes: false, interpretedSyntax: .inlineOnlyPreservingWhitespace, failurePolicy: .returnPartiallyParsedIfPossible)
        guard var parsed = try? AttributedString(markdown: text, options: options) else { return AttributedString(source) }
        for run in parsed.runs {
            if let link = run.link, !isWeb(link) { parsed[run.range].link = nil }
        }
        return parsed
    }

    static func isWeb(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), url.host?.isEmpty == false else { return false }
        return scheme == "https" || scheme == "http"
    }

    private static func dropImages(_ text: String) -> String {
        text.replacingOccurrences(of: #"!\[([^\]]*)\]\(([^)\s]*)[^)]*\)"#, with: "[$1]($2)", options: .regularExpression)
    }

    static func closeOpenMarks(_ text: String) -> String {
        var out = text
        let ticks = text.filter { $0 == "`" }.count
        if ticks % 2 == 1, let last = out.lastIndex(of: "`") {
            if out.index(after: last) == out.endIndex { out.remove(at: last) } else { out += "`" }
        }
        let outside = out.replacingOccurrences(of: "`[^`]*`", with: "", options: .regularExpression)
        let pairs = outside.components(separatedBy: "**").count - 1
        if pairs % 2 == 1 {
            if out.hasSuffix("**") { out.removeLast(2) } else { out += out.hasSuffix("*") ? "*" : "**" }
        }
        out = out.replacingOccurrences(of: #"\[([^\]\n]*)\]\([^)\n]*$"#, with: "$1", options: .regularExpression)
        return out
    }
}

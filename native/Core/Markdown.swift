import Foundation

indirect enum Block: Equatable {
    case paragraph(String)
    case heading(Int, String)
    case item(depth: Int, marker: String, text: String)
    case code(String, language: String = "")
    case quote([Block])
    case table([[String]])
    case image(String, source: String)
    case visual(String, file: String)
    case inside(depth: Int, Block)
    case rule
}

enum Markdown {
    static func blocks(_ source: String) -> [Block] {
        var out: [Block] = []
        var prose: [String] = []
        var indents: [Int] = []
        var gap = false
        let lines = source.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\t", with: "    ").components(separatedBy: "\n")
        var i = 0

        func put(_ block: Block, at indent: Int) {
            while let last = indents.last, indent <= last { indents.removeLast() }
            out.append(indents.isEmpty ? block : .inside(depth: min(3, indents.count - 1), block))
        }
        func flush() {
            if !prose.isEmpty { put(.paragraph(prose.joined(separator: "\n")), at: proseIndent) }
            prose = []
        }
        var proseIndent = 0

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let indent = line.prefix(while: { $0 == " " }).count
            if trimmed.isEmpty {
                flush()
                gap = true
                i += 1
                continue
            }
            defer { gap = false }
            if let fence = fenceMark(trimmed) {
                flush()
                var body: [String] = []
                i += 1
                while i < lines.count, !closes(lines[i], fence) {
                    body.append(String(lines[i].dropFirst(min(indent, lines[i].prefix(while: { $0 == " " }).count))))
                    i += 1
                }
                i += 1
                while body.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { body.removeLast() }
                let language = trimmed.drop(while: { $0 == fence.first }).trimmingCharacters(in: .whitespaces)
                if !body.isEmpty { put(.code(body.joined(separator: "\n"), language: String(language.prefix(while: { !$0.isWhitespace }).prefix(20))), at: indent) }
                continue
            }
            if let visual = visual(trimmed) {
                flush()
                put(visual, at: indent)
            } else if let image = image(trimmed) {
                flush()
                put(image, at: indent)
            } else if let (level, text) = heading(trimmed) {
                flush()
                put(.heading(level, text), at: indent)
            } else if isRule(trimmed) {
                flush()
                put(.rule, at: indent)
            } else if trimmed.hasPrefix(">") {
                flush()
                var quoted: [String] = []
                while i < lines.count {
                    let next = lines[i].trimmingCharacters(in: .whitespaces)
                    guard next.hasPrefix(">") else { break }
                    let rest = next.dropFirst()
                    quoted.append(String(rest.first == " " ? rest.dropFirst() : rest))
                    i += 1
                }
                put(.quote(blocks(quoted.joined(separator: "\n"))), at: indent)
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
                put(.table(rows.map { Array(($0 + Array(repeating: "", count: width)).prefix(width)) }), at: indent)
                continue
            } else if let (marker, text) = item(trimmed) {
                flush()
                while let last = indents.last, indent <= last { indents.removeLast() }
                indents.append(indent)
                out.append(.item(depth: min(3, indents.count - 1), marker: marker, text: text))
            } else if !gap, prose.isEmpty, case .item(let depth, let marker, let text)? = out.last {
                out[out.count - 1] = .item(depth: depth, marker: marker, text: text + "\n" + trimmed)
            } else {
                if prose.isEmpty { proseIndent = indent }
                prose.append(trimmed)
            }
            i += 1
        }
        flush()
        return out
    }

    private static func visual(_ line: String) -> Block? {
        guard line.hasPrefix("::orca-visual{") else { return nil }
        func part(_ name: String) -> String {
            guard let found = line.range(of: "\(name)=\"", options: .literal) else { return "" }
            return String(line[found.upperBound...].prefix { $0 != "\"" })
        }
        let title = part("title")
        return .visual(title, file: part("file"))
    }

    private static func image(_ line: String) -> Block? {
        guard line.hasPrefix("!["), line.hasSuffix(")"), let middle = line.range(of: "]("), !line[middle.upperBound...].dropLast().contains(")") else { return nil }
        let source = line[middle.upperBound...].dropLast().trimmingCharacters(in: CharacterSet(charactersIn: " <>"))
        return .image(String(line[line.index(line.startIndex, offsetBy: 2)..<middle.lowerBound]), source: source.components(separatedBy: " \"")[0])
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
        if row.hasSuffix("|"), !row.hasSuffix("\\|") { row.removeLast() }
        var cells = [""]
        var (code, skip) = (false, false)
        for letter in row {
            if skip {
                cells[cells.count - 1] += letter == "|" ? "|" : "\\" + String(letter)
                skip = false
            } else if letter == "\\" {
                skip = true
            } else if letter == "|", !code {
                cells.append("")
            } else {
                if letter == "`" { code.toggle() }
                cells[cells.count - 1].append(letter)
            }
        }
        if skip { cells[cells.count - 1] += "\\" }
        return cells.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func item(_ line: String) -> (marker: String, text: String)? {
        guard let first = line.first else { return nil }
        var marker = ""
        var text = ""
        if "-*+•".contains(first), line.dropFirst().first == " " {
            marker = "•"
            text = String(line.dropFirst(2))
        } else {
            let digits = line.prefix(while: { $0.isASCII && $0.isNumber })
            guard (1...3).contains(digits.count) else { return nil }
            let after = line.dropFirst(digits.count)
            guard let dot = after.first, ".)".contains(dot), after.dropFirst().first == " " else { return nil }
            marker = "\(digits)."
            text = String(after.dropFirst(2))
        }
        text = text.trimmingCharacters(in: .whitespaces)
        for (box, mark) in [("[ ] ", "☐"), ("[x] ", "☑"), ("[X] ", "☑")] where text.hasPrefix(box) {
            marker = mark
            text = String(text.dropFirst(box.count))
        }
        return (marker, text)
    }

    static func inline(_ source: String) -> AttributedString {
        let text = closeOpenMarks(dropImages(source))
        let options = AttributedString.MarkdownParsingOptions(allowsExtendedAttributes: false, interpretedSyntax: .inlineOnlyPreservingWhitespace, failurePolicy: .returnPartiallyParsedIfPossible)
        guard var parsed = try? AttributedString(markdown: text, options: options) else { return AttributedString(source) }
        for run in parsed.runs {
            guard let link = run.link else { continue }
            let bare = String(parsed[run.range].characters).contains("://")
            if bare || !isWeb(link) && itemNumber(link) == nil { parsed[run.range].link = nil }
        }
        linkBareAddresses(&parsed)
        return parsed
    }

    private static func linkBareAddresses(_ text: inout AttributedString) {
        let plain = String(text.characters)
        guard plain.contains("://") else { return }
        var from = plain.startIndex
        while let found = plain.range(of: #"https?://[^\s<>"'`，。、；：！？（）「」『』【】]+"#, options: .regularExpression, range: from..<plain.endIndex) {
            from = found.upperBound
            var address = String(plain[found])
            while let last = address.last, ".,;:!?)]}*_".contains(last) {
                if last == ")", address.filter({ $0 == "(" }).count >= address.filter({ $0 == ")" }).count { break }
                address.removeLast()
            }
            guard let url = URL(string: address), isWeb(url) else { continue }
            let start = text.index(text.startIndex, offsetByCharacters: plain.distance(from: plain.startIndex, to: found.lowerBound))
            let range = start..<text.index(start, offsetByCharacters: address.count)
            let busy = text[range].runs.contains { $0.link != nil || $0.inlinePresentationIntent?.contains(.code) == true }
            if !busy { text[range].link = url }
        }
    }

    static func itemNumber(_ url: URL) -> Int? {
        let text = url.absoluteString
        guard Commands.fits(text, "item:[1-9][0-9]{0,9}") else { return nil }
        return Int(text.dropFirst(5))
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

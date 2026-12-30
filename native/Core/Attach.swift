import Foundation

enum Attach {
    static let most = 20
    private static let shape = try! NSRegularExpression(pattern: #"(?<![\w"'`])(?:@"(?:\\"|[^"\n])*"|@'[^'\n]*'|@/\S+)"#)

    static func isFine(_ path: String) -> Bool {
        path.hasPrefix("/") && path.count > 1 && path.utf16.count <= 4096 && !path.contains("\n") && !path.unicodeScalars.contains(where: Commands.isHidden)
    }

    static func token(_ path: String) -> String {
        if !path.contains(where: { $0.isWhitespace || $0 == "@" }) { return "@" + path }
        if !path.contains("\"") { return "@\"\(path)\"" }
        return path.contains("'") ? "@\"\(path.replacingOccurrences(of: "\"", with: "\\\""))\"" : "@'\(path)'"
    }

    static func join(_ text: String, _ paths: [String]) -> String {
        let text = Commands.tidy(text)
        return ((text.isEmpty ? [] : [text]) + paths.map(token)).joined(separator: "\n")
    }

    static func split(_ text: String) -> (text: String, paths: [String]) {
        let whole = text as NSString
        var found = shape.matches(in: text, range: NSRange(location: 0, length: whole.length)).compactMap { match -> (range: NSRange, path: String)? in
            let path = path(of: whole.substring(with: match.range))
            return isFine(path) ? (match.range, path) : nil
        }
        var end = whole.length
        var tail: [String] = []
        while let last = found.last, whole.substring(with: NSRange(location: NSMaxRange(last.range), length: end - NSMaxRange(last.range))).allSatisfy(\.isWhitespace) {
            tail.insert(last.path, at: 0)
            end = last.range.location
            found.removeLast()
        }
        let rest = NSMutableString(string: whole.substring(to: end))
        for one in found.reversed() { rest.replaceCharacters(in: one.range, with: name(one.path)) }
        return ((rest as String).trimmingCharacters(in: .whitespacesAndNewlines), tail)
    }

    static func name(_ path: String) -> String { (path as NSString).lastPathComponent }

    static func isPasted(_ path: String) -> Bool { Commands.fits(name(path), "orca-paste-[0-9]{13}-[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\\.[a-z]{3,4}") }

    private static func path(of token: String) -> String {
        let bare = String(token.dropFirst())
        switch bare.first {
        case "\"": return String(bare.dropFirst().dropLast()).replacingOccurrences(of: "\\\"", with: "\"")
        case "'": return String(bare.dropFirst().dropLast())
        default: return bare
        }
    }
}

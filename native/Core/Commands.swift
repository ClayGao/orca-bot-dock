import Foundation

struct OrcaCommand: Equatable {
    let args: [String]
    let timeout: Double

    fileprivate init(_ args: [String], timeout: Double = Tuning.readTimeout) {
        self.args = args
        self.timeout = timeout
    }
}

enum Refusal: Error, Equatable {
    case badName, badID, badText, badHost
}

enum Commands {
    static let maxText = 24000

    private static let uuidShape = "[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}"
    private static let nameShape = "[^\\p{C}\\p{Zl}\\p{Zp}\\-][^\\p{C}\\p{Zl}\\p{Zp}]{0,99}"
    private static let keyShape = "[A-Za-z0-9][A-Za-z0-9-]{0,63}\\.[a-z0-9-]{1,64}"

    static func fits(_ value: String, _ shape: String) -> Bool {
        value.range(of: "\\A(?:\(shape))\\z", options: .regularExpression) != nil
    }

    static func isID(_ value: String) -> Bool { fits(value, uuidShape) }
    static func isBotName(_ value: String) -> Bool { fits(value, nameShape) }
    static func isHost(_ value: String) -> Bool {
        fits(value, nameShape) && value == value.trimmingCharacters(in: .whitespacesAndNewlines) && value.lowercased() != "local"
    }

    static func isChat(_ chat: ChatRef) -> Bool { isID(chat.id) && chat.host.map(isHost) != false }
    static func isPluginKey(_ value: String) -> Bool { fits(value, keyShape) }

    static func isSendable(_ text: String) -> Bool {
        guard !text.isEmpty, text.utf16.count <= maxText else { return false }
        guard text == text.trimmingCharacters(in: .whitespacesAndNewlines), !text.hasPrefix("/") else { return false }
        return !text.unicodeScalars.contains(where: isHidden)
    }

    static func isHidden(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x0A: false
        case 0x00...0x1F, 0x7F...0x9F: true
        case 0x200B, 0x200E, 0x200F, 0x2028, 0x2029, 0x2060...0x2064, 0xFEFF: true
        case 0x202A...0x202E, 0x2066...0x206F: true
        case 0xE0000...0xE007F: true
        default: false
        }
    }

    static func tidy(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\t", with: "  ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func bots() -> OrcaCommand { OrcaCommand(["bot", "list", "--json"]) }
    static func agents(on host: String? = nil) throws -> OrcaCommand { OrcaCommand(["agent", "list"] + (try ending(host))) }
    static func plugins() -> OrcaCommand { OrcaCommand(["plugin", "list", "--json"]) }

    static func chats(bot: String, on host: String? = nil) throws -> OrcaCommand {
        OrcaCommand(["bot", "chats", "--bot", try name(bot)] + (try ending(host)))
    }

    static func items(bot: String, on host: String? = nil) throws -> OrcaCommand {
        OrcaCommand(["bot", "item", "list", "--bot", try name(bot), "--limit", "100"] + (try ending(host)))
    }

    static func read(chat: ChatRef) throws -> OrcaCommand {
        OrcaCommand(["agent", "read", try session(chat.id), "--limit", "60"] + (try ending(chat.host)))
    }

    static func open(chat: ChatRef, bot: String) throws -> OrcaCommand {
        guard chat.host == nil else { throw Refusal.badHost }
        return OrcaCommand(["bot", "chats", "open", try session(chat.id), "--bot", try name(bot), "--focus", "--json"])
    }

    static func send(chat: ChatRef, text: String, retry: String? = nil) throws -> OrcaCommand {
        guard isSendable(text) else { throw Refusal.badText }
        var args = ["agent", "send", "--id", try session(chat.id), "--text=\(text)"]
        if let retry {
            guard isID(retry) else { throw Refusal.badID }
            args += ["--retry-request", retry]
        }
        return OrcaCommand(args + (try ending(chat.host)), timeout: Tuning.sendTimeout)
    }

    private static func ending(_ host: String?) throws -> [String] {
        guard let host else { return ["--json"] }
        guard isHost(host) else { throw Refusal.badHost }
        return ["--environment", host, "--json"]
    }

    private static func name(_ value: String) throws -> String {
        guard isBotName(value) else { throw Refusal.badName }
        return value
    }

    private static func session(_ value: String) throws -> String {
        guard isID(value) else { throw Refusal.badID }
        return "orca_session_id:\(value)"
    }

    static func isAllowed(_ args: [String]) -> Bool {
        let session = "orca_session_id:\(uuidShape)"
        let here: [[String]] = [
            ["bot", "list", "--json"],
            ["plugin", "list", "--json"],
            ["bot", "chats", "open", session, "--bot", nameShape, "--focus", "--json"]
        ]
        let anywhere: [[String]] = [
            ["agent", "list", "--json"],
            ["bot", "chats", "--bot", nameShape, "--json"],
            ["bot", "item", "list", "--bot", nameShape, "--limit", "100", "--json"],
            ["agent", "read", session, "--limit", "60", "--json"],
            ["agent", "send", "--id", session, "TEXT", "--json"],
            ["agent", "send", "--id", session, "TEXT", "--retry-request", uuidShape, "--json"]
        ]
        func fit(_ args: [String], _ shapes: [[String]]) -> Bool {
            shapes.contains { shape in
                shape.count == args.count && zip(shape, args).allSatisfy { part, arg in
                    part == "TEXT" ? arg.hasPrefix("--text=") && isSendable(String(arg.dropFirst(7))) : fits(arg, part)
                }
            }
        }
        if args.count > 3, args[args.count - 3] == "--environment" {
            return isHost(args[args.count - 2]) && fit(args.dropLast(3) + args.suffix(1), anywhere)
        }
        return fit(args, here + anywhere)
    }
}

import Foundation

enum Links {
    static func bot(_ id: String, item: Int? = nil) -> URL? {
        guard Commands.isID(id) else { return nil }
        guard let item else { return URL(string: "orca://bot/\(id)") }
        guard (1...9_999_999_999).contains(item) else { return nil }
        return URL(string: "orca://bot/\(id)?botItem=\(item)")
    }
}

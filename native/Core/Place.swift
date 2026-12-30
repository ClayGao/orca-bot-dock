import Foundation

struct Host: Hashable {
    let on: String
    let name: String
}

struct ChatRef: Hashable {
    let host: String?
    let id: String

    init(_ id: String, on host: String? = nil) {
        self.id = id
        self.host = host
    }
}

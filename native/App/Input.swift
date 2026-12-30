import AppKit

struct Enclosure: Identifiable, Equatable {
    let id = UUID()
    var path: String
    var folder = false
    var pasted = false
    var image: NSImage?
}

enum Pasted: Equatable {
    case files([URL])
    case image(Data)
    case other

    static let types: [NSPasteboard.PasteboardType] = [.fileURL, .png, .tiff]

    static func read(_ board: NSPasteboard) -> Pasted {
        let types = board.types ?? []
        if types.contains(.fileURL) {
            let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
            if !files.isEmpty { return .files(files) }
        }
        guard !types.contains(.string), let kind = [.png, .tiff].first(where: types.contains), let data = board.data(forType: kind) else { return .other }
        return .image(data)
    }
}

final class PasteBin: @unchecked Sendable {
    static let keeps: TimeInterval = 7 * 24 * 3600
    static let largest = 50 * 1024 * 1024
    let folder: URL?

    init(folder: URL? = nil) { self.folder = folder }

    func save(_ data: Data, now: Date = Date()) -> Enclosure? {
        guard let folder, data.count <= 8 * Self.largest else { return nil }
        let isPNG = data.starts(with: [0x89, 0x50, 0x4E, 0x47])
        guard let png = isPNG ? data : NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]), png.count <= Self.largest, let image = Avatars.shrink(png) else { return nil }
        let file = folder.appending(path: "orca-paste-\(Int(now.timeIntervalSince1970 * 1000))-\(UUID().uuidString.lowercased()).png")
        let files = FileManager.default
        try? files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        sweep(now: now)
        guard files.createFile(atPath: file.path, contents: png, attributes: [.posixPermissions: 0o600]) else { return nil }
        return Enclosure(path: file.path, pasted: true, image: image)
    }

    func remove(_ path: String) {
        guard let folder, Attach.isPasted(path), (path as NSString).deletingLastPathComponent == folder.path else { return }
        try? FileManager.default.removeItem(atPath: path)
    }

    func sweep(now: Date = Date()) {
        guard let folder else { return }
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where Attach.isPasted(name) {
            let made = Double(name.dropFirst("orca-paste-".count).prefix(13)) ?? .infinity
            if now.timeIntervalSince1970 - made / 1000 > Self.keeps { remove(folder.path + "/" + name) }
        }
    }
}

extension Store {
    func composed(for id: String) -> String { Attach.join(drafts[id] ?? "", (files[id] ?? []).map(\.path)) }

    func isBusy(_ id: String) -> Bool { bot(id)?.chat.flatMap { readings[$0]?.talk?.working } ?? false }

    private func agent(for text: String, in chat: ChatRef?) -> String? { Commands.isCompact(text) ? chat.flatMap { agents[$0]?.agent } : nil }

    func canSend(from id: String, now: Bool = false) -> Bool {
        guard let bot = bot(id), !bot.away, let chat = bot.chat, chat.host == bot.host?.on, saving[id, default: 0] == 0 else { return false }
        let text = composed(for: id)
        return Commands.isSendable(text, to: now ? nil : agent(for: text, in: chat)) && !outbox.isSending(to: chat)
    }

    func problem(for id: String) -> String? {
        let text = composed(for: id)
        if text.isEmpty || Commands.isSendable(text, to: agent(for: text, in: bot(id)?.chat)) { return nil }
        if text.utf16.count > Commands.maxText { return words.tooLong }
        guard text.hasPrefix("/") else { return words.refused }
        if Commands.isCompact(text) { return words.compactInOrca }
        return ["/clear", "/new"].contains(text.lowercased()) ? words.clearInOrca : words.onlyCompact
    }

    func problem(with answer: String) -> String? {
        let text = Commands.tidy(answer)
        if text.isEmpty || Commands.isSendable(text) { return nil }
        return text.utf16.count > Commands.maxText ? words.tooLong : text.hasPrefix("/") ? words.slashAnswer : words.refused
    }

    @discardableResult
    func attach(_ urls: [URL], to id: String) -> Bool {
        guard takesFiles(id) else { return false }
        var list = files[id] ?? []
        var refused = false
        for url in urls {
            guard let path = (url as NSURL).filePathURL?.path, Attach.isFine(path) else { refused = true; continue }
            if !list.contains(where: { $0.path == path }) { list.append(Enclosure(path: path, folder: url.hasDirectoryPath)) }
        }
        snags[id] = refused ? words.oddFile : list.count > Attach.most ? words.tooManyFiles(Attach.most) : nil
        files[id] = Array(list.prefix(Attach.most))
        return !urls.isEmpty
    }

    @discardableResult
    func paste(_ data: Data, to id: String) -> Task<Void, Never>? {
        guard takesFiles(id) else { return nil }
        guard files[id, default: []].count + saving[id, default: 0] < Attach.most else {
            snags[id] = words.tooManyFiles(Attach.most)
            return nil
        }
        snags[id] = nil
        saving[id, default: 0] += 1
        let bin = bin
        return Task {
            let saved = await Task.detached(priority: .userInitiated) { bin.save(data) }.value
            self.saving[id, default: 1] -= 1
            if let saved { self.files[id, default: []].append(saved) } else { self.snags[id] = self.words.notSaved }
        }
    }

    func detach(_ file: Enclosure, from id: String) {
        files[id]?.removeAll { $0.id == file.id }
        snags[id] = nil
        if file.pasted { bin.remove(file.path) }
    }

    private func takesFiles(_ id: String) -> Bool {
        guard let bot = bot(id) else { return false }
        if let host = bot.host { snags[id] = words.farFiles(host.name) }
        return bot.host == nil
    }
}

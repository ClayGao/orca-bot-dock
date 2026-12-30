import Darwin
import Foundation

@MainActor
final class Control {
    private let path: String
    private var listener: DispatchSourceRead?
    private var clients: [Int32: DispatchSourceRead] = [:]
    private var buffers: [Int32: Data] = [:]
    var onLine: (String) -> String? = { _ in nil }
    var onArrive: () -> Void = {}
    var onLeave: () -> Void = {}

    init(path: String) { self.path = path }

    static func lock(_ path: String) -> Int32? {
        let fd = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard fd >= 0 else { return nil }
        for _ in 0..<40 {
            if flock(fd, LOCK_EX | LOCK_NB) == 0 { return fd }
            usleep(50_000)
        }
        close(fd)
        return nil
    }

    func listen() -> Bool {
        var address = sockaddr_un()
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return false }
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        unlink(path)
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard bound == 0, chmod(path, 0o600) == 0, Darwin.listen(fd, 8) == 0 else {
            close(fd)
            return false
        }
        prepare(fd)
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.accept(from: fd) } }
        source.setCancelHandler { close(fd) }
        source.resume()
        listener = source
        return true
    }

    func shut() {
        unlink(path)
        listener?.cancel()
        clients.values.forEach { $0.cancel() }
    }

    private func prepare(_ fd: Int32) {
        _ = fcntl(fd, F_SETFL, O_NONBLOCK)
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
    }

    private func accept(from fd: Int32) {
        let client = Darwin.accept(fd, nil, nil)
        guard client >= 0 else { return }
        var user: uid_t = 0
        var group: gid_t = 0
        guard getpeereid(client, &user, &group) == 0, user == getuid(), clients.count < 16 else {
            close(client)
            return
        }
        prepare(client)
        let source = DispatchSource.makeReadSource(fileDescriptor: client, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.read(client) } }
        source.setCancelHandler { close(client) }
        clients[client] = source
        source.resume()
        onArrive()
    }

    private func drop(_ client: Int32) {
        guard let source = clients.removeValue(forKey: client) else { return }
        buffers[client] = nil
        source.cancel()
        onLeave()
    }

    private func read(_ client: Int32) {
        var chunk = [UInt8](repeating: 0, count: 4096)
        let count = Darwin.read(client, &chunk, chunk.count)
        if count < 0, errno == EAGAIN || errno == EINTR { return }
        guard count > 0 else { return drop(client) }
        var pending = buffers[client] ?? Data()
        pending.append(contentsOf: chunk[0..<count])
        while let end = pending.firstIndex(of: 10) {
            let line = String(decoding: pending[pending.startIndex..<end], as: UTF8.self)
            pending = Data(pending[pending.index(after: end)...])
            if let reply = onLine(line) {
                let bytes = Array((reply + "\n").utf8)
                _ = write(client, bytes, bytes.count)
            }
        }
        if pending.count > 8192 { return drop(client) }
        buffers[client] = pending
    }
}

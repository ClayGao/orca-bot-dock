import Darwin
import Foundation

struct CallFailure: Error, Equatable {
    var code: String
    var requestID: String?
    var mayHaveRun = false

    static let unreachable: Set<String> = ["remote_runtime_unavailable", "runtime_unavailable", "runtime_timeout", "timeout"]
    static let replyLost: Set<String> = ["remote_runtime_unavailable", "runtime_timeout", "invalid_runtime_response"]

    var hostIsAway: Bool { Self.unreachable.contains(code) }
}

typealias CallResult = Result<[String: Any], CallFailure>

protocol OrcaRunning: Sendable {
    func run(_ command: OrcaCommand) async -> CallResult
}

final class OrcaRunner: OrcaRunning, @unchecked Sendable {
    static let defaultPath = "/Applications/Orca.app/Contents/Resources/bin/orca"
    private static let maxOutput = 32 * 1024 * 1024

    private let path: String
    private let environment: [String]
    private let queue = DispatchQueue(label: "bot-dock.orca", qos: .userInitiated, attributes: .concurrent)
    private let timeoutScale: Double
    private let onlyReads: Bool

    init(path: String = OrcaRunner.defaultPath, inherited: [String: String] = ProcessInfo.processInfo.environment, timeoutScale: Double = 1, onlyReads: Bool = false) {
        self.onlyReads = onlyReads
        self.path = path
        self.timeoutScale = timeoutScale
        var env = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        for key in ["HOME", "USER", "LOGNAME", "TMPDIR", "LANG", "ORCA_USER_DATA_PATH"] {
            if let value = inherited[key] { env[key] = value }
        }
        environment = env.map { "\($0.key)=\($0.value)" }
    }

    func run(_ command: OrcaCommand) async -> CallResult {
        guard Commands.isAllowed(command) else { return .failure(CallFailure(code: "refused")) }
        guard !onlyReads || Commands.onlyReads(command.args) else { return .failure(CallFailure(code: "only_reads")) }
        return await withCheckedContinuation { done in
            queue.async { done.resume(returning: self.call(command)) }
        }
    }

    private func call(_ command: OrcaCommand) -> CallResult {
        var ends: [Int32] = [0, 0]
        guard pipe(&ends) == 0 else { return .failure(CallFailure(code: "pipe_failed")) }
        let (readEnd, writeEnd) = (ends[0], ends[1])
        defer { close(readEnd) }

        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_adddup2(&actions, writeEnd, 1)
        posix_spawn_file_actions_addopen(&actions, 2, "/dev/null", O_WRONLY, 0)

        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT))
        posix_spawnattr_setpgroup(&attributes, 0)

        var pid: pid_t = 0
        let argv = ([path] + command.args).map { strdup($0) } + [nil]
        let envp = environment.map { strdup($0) } + [nil]
        defer { (argv + envp).forEach { free($0) } }
        let spawned = posix_spawn(&pid, path, &actions, &attributes, argv, envp)
        close(writeEnd)
        guard spawned == 0 else { return .failure(CallFailure(code: spawned == ENOENT ? "not_found" : "spawn_failed")) }

        let (data, ended) = drain(readEnd, until: Date().addingTimeInterval(command.timeout * timeoutScale))
        if !ended { kill(-pid, SIGKILL) }
        var status: Int32 = 0
        let deadline = Date().addingTimeInterval(1)
        while waitpid(pid, &status, WNOHANG) == 0 {
            if Date() > deadline { kill(-pid, SIGKILL) }
            usleep(2000)
        }
        if !ended { return .failure(CallFailure(code: "timeout", mayHaveRun: true)) }
        return Self.understand(data)
    }

    private func drain(_ fd: Int32, until deadline: Date) -> (Data, Bool) {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 65536)
        while true {
            let left = deadline.timeIntervalSinceNow
            guard left > 0, data.count < Self.maxOutput else { return (data, false) }
            var watch = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&watch, 1, Int32(min(left * 1000 + 1, 60000)))
            if ready < 0, errno != EINTR { return (data, false) }
            guard ready > 0 else { continue }
            let count = read(fd, &buffer, buffer.count)
            if count == 0 { return (data, true) }
            if count > 0 { data.append(contentsOf: buffer[0..<count]) } else if errno != EINTR { return (data, false) }
        }
    }

    static func understand(_ data: Data) -> CallResult {
        guard let top = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return .failure(CallFailure(code: "bad_output", mayHaveRun: true))
        }
        if top["ok"] as? Bool == true, let result = top["result"] as? [String: Any] { return .success(result) }
        let error = top["error"] as? [String: Any]
        let detail = error?["data"] as? [String: Any]
        let code = (error?["code"] as? String).flatMap { Commands.fits($0, "[A-Za-z0-9_.-]{1,48}") ? $0 : nil } ?? "cli_error"
        let unsent = detail?["requestSent"] as? Bool == false
        let request = (detail?["orchestrationRequestId"] as? String).flatMap { Commands.isID($0) ? $0 : nil }
        return .failure(CallFailure(code: code, requestID: unsent ? nil : request, mayHaveRun: !unsent && (request != nil || CallFailure.replyLost.contains(code))))
    }
}

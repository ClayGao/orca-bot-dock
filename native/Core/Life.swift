import Foundation

enum LifeVerdict: Equatable {
    case stay, leave
}

enum Life {
    static let staying: Set<String> = ["idle", "running", "restarting"]

    static func judge(_ result: CallResult, key: String) -> LifeVerdict {
        guard case .success(let list) = result, let status = Records.pluginStatus(list, key: key) else { return .leave }
        return staying.contains(status) ? .stay : .leave
    }
}

@MainActor
final class Lifeline {
    private let runner: OrcaRunning
    private let key: String
    private let quit: () -> Void
    private let checks: [Double]
    private let every: Double
    private var workers = 0
    private var watch: Task<Void, Never>?
    private var exitSource: DispatchSourceProcess?

    init(runner: OrcaRunning, key: String, checks: [Double] = Tuning.orphanChecks, every: Double = Tuning.orphanEvery, quit: @escaping () -> Void) {
        self.runner = runner
        self.key = key
        self.checks = checks
        self.every = every
        self.quit = quit
    }

    func follow(pid: pid_t) {
        guard pid > 1, kill(pid, 0) == 0 || errno == EPERM else { return quit() }
        let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.quit() } }
        source.resume()
        exitSource = source
        if kill(pid, 0) != 0, errno == ESRCH { quit() }
    }

    func workerArrived() {
        workers += 1
        watch?.cancel()
        watch = nil
    }

    func workerLeft() {
        workers = max(0, workers - 1)
        if workers == 0 { begin() }
    }

    func begin() {
        guard workers == 0, watch == nil else { return }
        watch = Task { [weak self] in
            var turn = 0
            var misses = 0
            while !Task.isCancelled {
                guard let self else { return }
                let wait = turn < self.checks.count ? self.checks[turn] : self.every
                turn += 1
                try? await Task.sleep(for: .seconds(wait))
                if Task.isCancelled { return }
                let answer = await self.runner.run(Commands.plugins())
                if Task.isCancelled { return }
                if Life.judge(answer, key: self.key) == .leave {
                    if case .failure(let failure) = answer, failure.code == "timeout" || failure.code == "bad_output", misses < 2 {
                        misses += 1
                        continue
                    }
                    self.quit()
                    return
                }
                misses = 0
            }
        }
    }
}

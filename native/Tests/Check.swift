import Foundation

@MainActor
enum Check {
    static var failures = 0
    static var count = 0
    static var name = ""

    static func that(_ fact: Bool, _ note: String, line: Int = #line) {
        count += 1
        if fact { return }
        failures += 1
        print("FAIL \(name) (line \(line)): \(note)")
    }

    static func test(_ title: String, _ body: () async throws -> Void) async {
        name = title
        let before = failures
        do { try await body() } catch { that(false, "threw \(error)") }
        print("\(failures == before ? "ok  " : "FAIL") \(title)")
    }

    static func until(_ seconds: Double = 3, _ fact: () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if fact() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return fact()
    }
}

final class FakeOrca: OrcaRunning, @unchecked Sendable {
    private let lock = NSLock()
    private var log: [[String]] = []
    var answer: @Sendable ([String]) async -> CallResult

    init(_ answer: @escaping @Sendable ([String]) async -> CallResult) { self.answer = answer }

    func run(_ command: OrcaCommand) async -> CallResult {
        lock.withLock { log.append(command.args) }
        return await answer(command.args)
    }

    var calls: [[String]] { lock.withLock { log } }
    var sends: [[String]] { calls.filter { $0.starts(with: ["agent", "send"]) } }
}

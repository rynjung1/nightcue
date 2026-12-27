/// One answer that one caller waits for, and that can come from several sides, such as the work itself and a time limit.
/// Only the first counts. It belongs to one actor and is only used there.
final class Answer<Value: Sendable> {
    private var result: Result<Value, any Error>?
    private var waiting: CheckedContinuation<Void, Never>?

    /// Whether the answer has come, so that nobody waits any more.
    var isGiven: Bool { result != nil }

    func give(_ result: Result<Value, any Error>) {
        guard self.result == nil else { return }
        self.result = result
        waiting?.resume()
        waiting = nil
    }

    /// Waits for the answer. A cancelled task goes on waiting, so somebody has to give one in any case.
    func wait(isolation: isolated any Actor) async throws -> Value {
        while true {
            if let result { return try result.get() }
            await withCheckedContinuation { waiting = $0 }
        }
    }
}

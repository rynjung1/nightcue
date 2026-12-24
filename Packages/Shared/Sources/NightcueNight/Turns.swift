/// Lets an actor do one call at a time, in the order they came. An actor alone lets other calls in at every
/// `await`. It belongs to one actor and is only used there.
final class Turns {
    /// Whether a call is going.
    private(set) var isBusy = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    /// Waits until every call before this one is done. Follow it with `defer { pass() }`.
    func take(isolation: isolated (any Actor)? = #isolation) async {
        guard isBusy else {
            isBusy = true
            return
        }
        await withCheckedContinuation { waiting.append($0) }
    }

    /// Lets the next call go on.
    func pass() {
        if waiting.isEmpty {
            isBusy = false
        } else {
            waiting.removeFirst().resume()
        }
    }
}

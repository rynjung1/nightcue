import Foundation

/// A time that stands still until the test moves it, so that a slow machine can't change the result.
/// `@unchecked Sendable` is safe because the lock guards it.
final class SetTime: @unchecked Sendable {
    private let lock = NSLock()
    private var instant = ContinuousClock.now

    var now: ContinuousClock.Instant { lock.withLock { instant } }

    func advance(by duration: Duration) { lock.withLock { instant += duration } }
}

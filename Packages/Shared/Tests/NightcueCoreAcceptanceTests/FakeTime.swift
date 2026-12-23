import Foundation
@testable import NightcueTestSupport

/// A time that stands still until a test moves it, so that a machine that stalls can't change the result.
/// `@unchecked Sendable` is safe because the lock guards it.
final class FakeTime: @unchecked Sendable {
    private let lock = NSLock()
    private var instant: ContinuousClock.Instant
    init(_ instant: ContinuousClock.Instant) { self.instant = instant }
    var now: ContinuousClock.Instant {
        get { lock.withLock { instant } }
        set { lock.withLock { instant = newValue } }
    }

    /// For the suites: waiting moves the time on at once.
    var forSuite: SuiteTime {
        SuiteTime(
            now: { self.now },
            wait: { duration in
                self.advance(by: duration)
                await Task.yield()
            })
    }

    private func advance(by duration: Duration) { lock.withLock { instant += duration } }
}

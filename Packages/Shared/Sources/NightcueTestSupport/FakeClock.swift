#if DEBUG

import Foundation
import NightcueCore

/// A clock that moves only when told to.
public final class FakeClock: NightcueClock {
    private let time: Locked<Date>

    /// Creates a clock stopped at `now`.
    public init(now: Date) {
        time = Locked(now)
    }

    /// The time the clock was last set or moved to.
    public var now: Date { time.withLock { $0 } }

    /// Moves the clock by a number of seconds.
    public func advance(by seconds: TimeInterval) {
        time.withLock { $0 += seconds }
    }

    /// Sets the clock to a time.
    public func set(_ now: Date) {
        time.withLock { $0 = now }
    }
}

#endif

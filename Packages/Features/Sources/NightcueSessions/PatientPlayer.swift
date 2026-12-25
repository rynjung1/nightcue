import NightcueCore
import Synchronization

/// The clock for limits, which goes on while the phone sleeps. A test can pass its own.
struct LimitClock: Sendable {
    let now: @Sendable () -> ContinuousClock.Instant
    /// Waits until `now` has reached the time.
    let sleep: @Sendable (_ until: ContinuousClock.Instant) async throws -> Void
}

extension LimitClock {
    /// Counts on `uptime`. Only that decides when a time is reached: a timer that wakes earlier waits
    /// again for what is left.
    init(uptime: @escaping @Sendable () -> ContinuousClock.Instant) {
        self.init(now: uptime) { end in
            while true {
                let left = end - uptime()
                guard left > .zero else { return }
                try await Task.sleep(until: .now + left, clock: .continuous)
            }
        }
    }
}

/// Waits for `work`, but not longer than until `deadline`.
///
/// Nothing is cancelled: work that takes longer goes on alone. What it gives then goes to `late`, and
/// nobody else gets it. Cancelling the caller changes nothing either.
///
/// After iOS suspended the app, the work and the timer may end together. So the clock decides whether
/// the work was in time, not which of them is first.
///
/// - Returns: Nil if the work wasn't done in time.
func within<Value: Sendable>(
    until deadline: ContinuousClock.Instant, on clock: LimitClock,
    _ work: @escaping @Sendable () async -> Value,
    late: @escaping @Sendable (Value) async -> Void = { _ in }
) async -> Value? {
    await withCheckedContinuation { continuation in
        let answer = FirstAnswer(continuation)
        let timer = Task {
            try? await clock.sleep(deadline)
            _ = answer.give(nil)
        }
        Task {
            let value = await work()
            let isInTime = clock.now() < deadline && answer.give(value)
            timer.cancel()
            if !isInTime {
                _ = answer.give(nil)
                await late(value)
            }
        }
    }
}

/// Passes on the first of two answers.
private final class FirstAnswer<Value: Sendable>: Sendable {
    private let waiting: Mutex<CheckedContinuation<Value?, Never>?>

    init(_ continuation: CheckedContinuation<Value?, Never>) { waiting = Mutex(continuation) }

    /// Whether this one was the first.
    func give(_ value: Value?) -> Bool {
        let first = waiting.withLock { waiting in
            defer { waiting = nil }
            return waiting
        }
        first?.resume(returning: value)
        return first != nil
    }
}

/// The player, without ever waiting long for it. Call it only in turn, as the tracker does.
///
/// A start that took too long may still play when nobody waits for it any more. So it is silenced
/// when it comes back, unless a newer loop is wanted by then.
///
/// The player itself may take 5 seconds for a start, while headphones connect. The limit leaves room
/// for the way there and back.
actor PatientPlayer {
    private let player: any StudySoundPlayer
    private let startLimit: Duration
    private let stopLimit: Duration
    private let lookLimit: Duration
    private let clock: LimitClock

    /// Whether a loop should be playing, or is just being started.
    private var isWanted = false
    /// Stops of starts that came back late.
    private var silencing: Task<Void, Never>?

    init(
        _ player: any StudySoundPlayer, startLimit: Duration = .seconds(7),
        stopLimit: Duration = .seconds(2), lookLimit: Duration = .seconds(1),
        clock: LimitClock
    ) {
        self.player = player
        self.startLimit = startLimit
        self.stopLimit = stopLimit
        self.lookLimit = lookLimit
        self.clock = clock
    }

    /// False also if the player doesn't answer, twice. One answer that comes too late says nothing:
    /// iOS may have suspended the app in the middle.
    var isPlaying: Bool {
        get async {
            for _ in 1...2 {
                let answer = await within(until: clock.now() + lookLimit, on: clock) { [player] in
                    await player.isPlaying
                }
                if let answer { return answer }
            }
            return false
        }
    }

    /// - Parameter isTooLate: Whether the caller has a limit of its own that has passed.
    /// - Returns: Whether the loop plays. If not, for whatever reason, it is stopped.
    func start(
        signature: SignatureID, mode: ListeningMode,
        unless isTooLate: @escaping @Sendable () -> Bool = { false }
    ) async -> Bool {
        // First, so that no late start is silenced from here on: that stop could hit this loop.
        isWanted = true
        let deadline = clock.now() + startLimit
        await silencing?.value
        let isPlaying = await within(until: deadline, on: clock) { [player, clock] in
            // The last step before the player: iOS may have suspended the app since, and a start
            // would be heard for a moment before it is silenced.
            guard clock.now() < deadline, !isTooLate() else { return false }
            return (try? await player.start(signature: signature, mode: mode)) != nil
        } late: { isPlaying in
            if isPlaying { await self.silenceIfUnwanted() }
        }
        if isPlaying == true { return true }
        // It may play without ever coming back. And if it failed, a late one may have begun meanwhile.
        await stop()
        return false
    }

    func stop() async {
        isWanted = false
        await stopPlayer()
    }

    private func silenceIfUnwanted() {
        guard !isWanted else { return }
        silencing = Task { [silencing] in
            await silencing?.value
            await stopPlayer()
        }
    }

    private func stopPlayer() async {
        await within(until: clock.now() + stopLimit, on: clock) { [player] in await player.stop() }
    }
}

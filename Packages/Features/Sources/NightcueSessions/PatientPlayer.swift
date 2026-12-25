import NightcueCore
import Synchronization

/// Waits for `work`, but not longer than `limit`, on the clock that goes on while the phone sleeps.
///
/// Nothing is cancelled: work that takes longer goes on alone. What it gives then goes to `late`, and
/// nobody else gets it. Cancelling the caller changes nothing either.
///
/// - Returns: Nil if the work wasn't done in time.
func within<Value: Sendable>(
    _ limit: Duration, _ work: @escaping @Sendable () async -> Value,
    late: @escaping @Sendable (Value) async -> Void = { _ in }
) async -> Value? {
    await withCheckedContinuation { continuation in
        let answer = FirstAnswer(continuation)
        let timer = Task {
            try? await Task.sleep(for: limit, clock: .continuous)
            _ = answer.give(nil)
        }
        Task {
            let value = await work()
            if answer.give(value) { timer.cancel() } else { await late(value) }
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
actor PatientPlayer {
    private let player: any StudySoundPlayer
    private let startLimit: Duration
    private let stopLimit: Duration
    private let lookLimit: Duration

    /// Whether a loop should be playing, or is just being started.
    private var isWanted = false
    /// Stops of starts that came back late.
    private var silencing: Task<Void, Never>?

    init(
        _ player: any StudySoundPlayer, startLimit: Duration = .seconds(5),
        stopLimit: Duration = .seconds(2), lookLimit: Duration = .seconds(1)
    ) {
        self.player = player
        self.startLimit = startLimit
        self.stopLimit = stopLimit
        self.lookLimit = lookLimit
    }

    /// False also if the player doesn't answer.
    var isPlaying: Bool {
        get async {
            await within(lookLimit) { [player] in await player.isPlaying } ?? false
        }
    }

    /// - Returns: Whether the loop plays. If not, for whatever reason, it is stopped.
    func start(signature: SignatureID, mode: ListeningMode) async -> Bool {
        // First, so that no late start is silenced from here on: that stop could hit this loop.
        isWanted = true
        await silencing?.value
        let isPlaying = await within(startLimit) { [player] in
            (try? await player.start(signature: signature, mode: mode)) != nil
        } late: { isPlaying in
            if isPlaying { await self.silenceIfUnwanted() }
        }
        if let isPlaying {
            isWanted = isPlaying
            return isPlaying
        }
        // It may play without ever coming back.
        await stop()
        return false
    }

    func stop() async {
        isWanted = false
        await within(stopLimit) { [player] in await player.stop() }
    }

    private func silenceIfUnwanted() {
        guard !isWanted else { return }
        silencing = Task { [silencing] in
            await silencing?.value
            await within(stopLimit) { [player] in await player.stop() }
        }
    }
}

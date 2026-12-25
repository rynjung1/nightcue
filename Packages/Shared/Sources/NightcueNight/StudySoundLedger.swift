import Foundation

/// What the app's study player was asked for and hasn't answered yet, and which loop is still wanted.
///
/// The player lives as long as the app, and a ``NightCoordinator`` only until everything is deleted. So make one ledger
/// for each player, and give it to every coordinator that uses this player. Otherwise a new one doesn't know of a loop
/// that may still come, and could start a night beside it.
public final class StudySoundLedger: Sendable {
    /// What to do with a start that the player has answered.
    enum Verdict {
        /// It counts.
        case counts
        /// It was stopped meanwhile. Its loop has to be silenced.
        case silence
        /// It was stopped meanwhile, or has failed, and nothing has to be done about the sound.
        case ignore
    }

    private struct State {
        /// How many gates have used the player. Each gets a number, the latest the highest.
        var gates = 0
        /// The number of the last start. They count up.
        var lastNumber = 0
        /// Starts that the player hasn't answered yet and that nobody has stopped, and the gate of each.
        var wantedStarts: [Int: Int] = [:]
        /// The latest start that has succeeded, if neither a stop nor a later start that failed came after it.
        var wantedLoop: (number: Int, gate: Int)?
        /// Whether a stopped loop was left on, because a later start was still wanted: its start came back late, or
        /// its gate stopped it meanwhile.
        var isStoppedLoopOn = false
        /// Starts that the player hasn't answered yet, and the stops of a gate that closes.
        var pending = 0
        var lastWaiter = 0
        var waiting: [Int: CheckedContinuation<Bool, Never>] = [:]

        var isNothingWanted: Bool { wantedStarts.isEmpty && wantedLoop == nil }
    }
    private let state = Locked(State())

    /// Creates a ledger for a player that hasn't been asked for anything yet.
    public init() {}

    /// Returns the number of a new gate.
    func addGate() -> Int {
        state.withLock {
            $0.gates += 1
            return $0.gates
        }
    }

    /// Notes a start just before the player is asked, and returns its number. Follow it with ``succeeded(_:)`` or
    /// ``failed(_:)``, and then with ``answered()``.
    func begin(for gate: Int) -> Int {
        state.withLock {
            $0.pending += 1
            $0.lastNumber += 1
            $0.wantedStarts[$0.lastNumber] = gate
            return $0.lastNumber
        }
    }

    func succeeded(_ number: Int) -> Verdict {
        state.withLock {
            guard let gate = $0.wantedStarts.removeValue(forKey: number) else {
                if $0.isNothingWanted { return .silence }
                // A later start that is still wanted goes on.
                $0.isStoppedLoopOn = true
                return .ignore
            }
            if number > $0.wantedLoop?.number ?? 0 { $0.wantedLoop = (number, gate) }
            // This loop has taken its place.
            $0.isStoppedLoopOn = false
            return .counts
        }
    }

    func failed(_ number: Int) -> Verdict {
        state.withLock {
            guard $0.wantedStarts.removeValue(forKey: number) != nil else { return .ignore }
            // The loop before it is gone too.
            if let loop = $0.wantedLoop, loop.number < number { $0.wantedLoop = nil }
            guard $0.isStoppedLoopOn, $0.isNothingWanted else { return .ignore }
            $0.isStoppedLoopOn = false
            return .silence
        }
    }

    /// Stops what this gate and those before it have started. Returns false if a start of a later gate is wanted: then
    /// the player must not be stopped.
    func stop(for gate: Int) -> Bool {
        state.withLock {
            $0.wantedStarts = $0.wantedStarts.filter { $0.value > gate }
            if let loop = $0.wantedLoop, loop.gate <= gate {
                $0.wantedLoop = nil
                // It is still on, and has to be silenced if the later start fails.
                $0.isStoppedLoopOn = true
            }
            guard $0.isNothingWanted else { return false }
            $0.isStoppedLoopOn = false
            return true
        }
    }

    /// Stops every start, whoever made it, and notes the stop just before the player is asked for it. Follow it with
    /// ``answered()``.
    func beginStoppingAll() {
        state.withLock {
            $0.pending += 1
            $0.wantedStarts = [:]
            $0.wantedLoop = nil
            $0.isStoppedLoopOn = false
        }
    }

    /// The player has answered a start or a stop, and nothing more is done about it.
    func answered() {
        let waiting = state.withLock { state -> [CheckedContinuation<Bool, Never>] in
            state.pending -= 1
            guard state.pending == 0 else { return [] }
            defer { state.waiting = [:] }
            return Array(state.waiting.values)
        }
        for waiter in waiting { waiter.resume(returning: true) }
    }

    /// Waits until the player has answered everything. Returns false if that takes longer than this.
    func waitForAnswers(atMost limit: Duration) async -> Bool {
        let number = state.withLock {
            $0.lastWaiter += 1
            return $0.lastWaiter
        }
        var end: Task<Void, Never>?
        defer { end?.cancel() }
        return await withCheckedContinuation { waiter in
            let isDone = state.withLock {
                if $0.pending > 0 { $0.waiting[number] = waiter }
                return $0.pending == 0
            }
            if isDone { return waiter.resume(returning: true) }
            // Only now: a time that ran out before the waiter was noted would never wake it.
            end = Task {
                try? await Task.sleep(for: limit, clock: .continuous)
                state.withLock { $0.waiting.removeValue(forKey: number) }?.resume(returning: false)
            }
        }
    }
}

/// A value that only one thread at a time can touch.
///
/// `@unchecked Sendable` is safe here because `value` is private and every access goes through `lock`.
private final class Locked<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value

    init(_ value: Value) { self.value = value }

    func withLock<Result>(_ body: (inout Value) -> Result) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return body(&value)
    }
}

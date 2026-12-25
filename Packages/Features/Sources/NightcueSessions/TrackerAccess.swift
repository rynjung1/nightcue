import NightcueCore
import Synchronization

/// The only way from an action in Shortcuts, or a start or stop button in the app, to the app's
/// tracker.
///
/// iOS can run an action before the app has opened its stores. So the app registers how to get the
/// tracker, not the tracker: in the `init` of the app, before anything else can wait, with
/// `AppDependencyManager.shared.add(dependency:)`. Without it an action can't run at all.
///
/// Actions and buttons run one after the other, in the order in which they came, also while the stores
/// are opening: else a stop could overtake the start before it, and the loop would play on without the
/// study app. That holds for one access and its copies. So make one, keep it in a constant, register
/// that, as `add(dependency:)` may ask for its argument again for each action, and give the same one
/// to the buttons.
///
/// Each waits at most 30 seconds for the tracker, and then fails. A start is over with that. A stop
/// isn't: it is still done when the tracker comes, but never ends a session that was started after it.
/// Only if both came within 1 second may it end that session: then the order in which they got here
/// decides, not their times.
public struct TrackerAccess: Sendable {
    private let line: ActionLine
    private let clock: LimitClock

    /// Creates an access.
    ///
    /// - Parameters:
    ///   - uptime: A clock that can't be set and goes on while the phone sleeps. It has to be the one
    ///     of the tracker, which compares its times with those of the actions.
    ///   - tracker: Gives the one tracker of the app, and opens the stores first if need be. It is
    ///     asked once for each run, as the app may have another tracker after everything was deleted,
    ///     and not at all for a start whose turn comes too late. It may be asked again while it still
    ///     works on an earlier answer.
    public init(
        uptime: @escaping @Sendable () -> ContinuousClock.Instant = { ContinuousClock.now },
        _ tracker: @escaping @Sendable () async throws -> SessionTracker
    ) {
        self.init(limit: .seconds(30), clock: LimitClock(uptime: uptime), tracker)
    }

    init(
        limit: Duration, clock: LimitClock,
        _ tracker: @escaping @Sendable () async throws -> SessionTracker
    ) {
        line = ActionLine(limit: limit, clock: clock, tracker)
        self.clock = clock
    }

    /// Starts a session for a button in the app, see ``SessionTracker/start(app:mode:)``.
    ///
    /// Throws ``TrackerAccessError/tooLate``, and else whatever opening the stores or the tracker
    /// throws. That may name a file, so show words of your own.
    ///
    /// - Returns: The session as it is running, so without an end.
    @discardableResult
    public func start(app: StudyApp, mode: ListeningMode) async throws -> StudySession {
        // Before the step to the line, on which iOS may suspend the app.
        let time = clock.now()
        return try await line.start(app, mode, at: time)
    }

    /// Ends a session for a button in the app, see ``SessionTracker/stop(app:)``. Throws like
    /// ``start(app:mode:)``.
    ///
    /// - Parameter app: The app whose session it is. If another one is running, nothing changes. Nil
    ///   ends any.
    public func stop(app: StudyApp?) async throws {
        let time = clock.now()
        try await line.stop(app, at: time)
    }
}

/// Why a button in the app failed before it reached the tracker.
public enum TrackerAccessError: Error, Equatable, Sendable {
    /// The tracker didn't come within 30 seconds. A start is over: no session began. A stop is still
    /// done when the tracker comes.
    case tooLate
}

/// The actions and the buttons, one after the other.
private actor ActionLine {
    /// Times this close don't tell which of two actions came first. Each is read before the step to
    /// the line, so they may disagree with the places in it.
    private static let sameMoment: Duration = .seconds(1)

    /// When an action came, and what became of it.
    private struct Arrival: Sendable {
        let number: Int
        /// When it was asked for, for the tracker.
        let time: ContinuousClock.Instant
        let deadline: ContinuousClock.Instant
        let ticket = Ticket()
    }

    private let limit: Duration
    private let clock: LimitClock
    private let tracker: @Sendable () async throws -> SessionTracker

    private var last: Task<Void, Never>?
    private var arrived = 0
    /// When the last start in the line was asked for.
    private var lastStart: ContinuousClock.Instant?
    /// The number of the newest start that got the tracker.
    private var newestStart = 0

    init(
        limit: Duration, clock: LimitClock,
        _ tracker: @escaping @Sendable () async throws -> SessionTracker
    ) {
        self.limit = limit
        self.clock = clock
        self.tracker = tracker
    }

    func start(
        _ app: StudyApp, _ mode: ListeningMode, at time: ContinuousClock.Instant
    ) async throws -> StudySession {
        lastStart = time
        return try await inTurn(deadline: time + limit, asked: time) { arrival in
            guard self.clock.now() < arrival.deadline else { throw TrackerAccessError.tooLate }
            let tracker = try await self.askForTracker(until: arrival.deadline)
            guard self.isInTime(arrival) else { throw TrackerAccessError.tooLate }
            await self.noteStart(arrival)
            return try await tracker.start(app: app, mode: mode, asked: arrival.time)
        }
    }

    func stop(_ app: StudyApp?, at time: ContinuousClock.Instant) async throws {
        var asked = time
        // Behind a start of the same moment the place decides. Else this stop would spare its session
        // if it gets late, and the loop would play on.
        if let lastStart, lastStart > time, lastStart - time < Self.sameMoment { asked = lastStart }
        try await inTurn(deadline: time + limit, asked: asked) { arrival in
            // It waited for the others, not for the tracker, which may be there at once.
            let end = max(arrival.deadline, self.clock.now() + .seconds(1))
            let tracker = try await self.askForTracker(until: end) { tracker in
                await self.stopLate(app, arrival, tracker)
            }
            let isLate = !self.isInTime(arrival)
            try await tracker.stop(app: app, asked: arrival.time, isLate: isLate)
        }
    }

    /// Does the work after all that came before, and waits for it as long as the tracker may take.
    private func inTurn<Value: Sendable>(
        deadline: ContinuousClock.Instant, asked: ContinuousClock.Instant,
        _ work: @escaping @Sendable (Arrival) async throws -> Value
    ) async throws -> Value {
        arrived += 1
        let arrival = Arrival(number: arrived, time: asked, deadline: deadline)
        let turn = Task { [last] in
            await last?.value
            return try await work(arrival)
        }
        last = Task { _ = await turn.result }
        if let result = await within(until: arrival.deadline, on: clock, { await turn.result }) {
            return try result.get()
        }
        if arrival.ticket.expire() { throw TrackerAccessError.tooLate }
        // It has the tracker, and what that does has limits of its own.
        return try await turn.value
    }

    /// - Parameter late: Gets a tracker that comes too late.
    private func askForTracker(
        until end: ContinuousClock.Instant,
        late: @escaping @Sendable (SessionTracker) async -> Void = { _ in }
    ) async throws -> SessionTracker {
        let answer = await within(until: end, on: clock) { [tracker] in
            await Self.result { try await tracker() }
        } late: { answer in
            if let tracker = try? answer.get() { await late(tracker) }
        }
        guard let tracker = try answer?.get() else { throw TrackerAccessError.tooLate }
        return tracker
    }

    /// Asks both: the timer that ends the ticket may be late, if the app was suspended.
    nonisolated private func isInTime(_ arrival: Arrival) -> Bool {
        clock.now() < arrival.deadline && arrival.ticket.begin()
    }

    private func noteStart(_ arrival: Arrival) { newestStart = arrival.number }

    /// Does a stop whose tracker came too late, after all that waits now. Until then it doesn't keep
    /// the tracker: after "Delete everything" that has to go, and with it there is nothing to stop.
    private func stopLate(_ app: StudyApp?, _ arrival: Arrival, _ tracker: SessionTracker) {
        last = Task { [last, weak tracker] in
            await last?.value
            // A newer start has ended everything already, and its own session must go on.
            guard newestStart < arrival.number else { return }
            // Its error was reported already. An end that isn't saved stays noted.
            try? await tracker?.stop(app: app, asked: arrival.time, isLate: true)
        }
    }

    private static func result(
        _ work: () async throws -> SessionTracker
    ) async -> Result<SessionTracker, any Error> {
        do { return .success(try await work()) } catch { return .failure(error) }
    }
}

/// Decides once whether an action began before iOS was told that it failed.
private final class Ticket: Sendable {
    private enum State { case waiting, begun, expired }
    private let state = Mutex(State.waiting)

    /// False if it has expired.
    func begin() -> Bool { change(to: .begun) }
    /// False if it has begun.
    func expire() -> Bool { change(to: .expired) }

    private func change(to next: State) -> Bool {
        state.withLock {
            guard $0 == .waiting else { return false }
            $0 = next
            return true
        }
    }
}

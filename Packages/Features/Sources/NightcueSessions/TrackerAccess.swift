import NightcueCore
import Synchronization

/// The only way from an action in Shortcuts to the app's tracker.
///
/// iOS can run an action before the app has opened its stores. So the app registers how to get the
/// tracker, not the tracker: in the `init` of the app, before anything else can wait, with
/// `AppDependencyManager.shared.add(dependency:)`. Without it an action can't run at all.
///
/// The actions run one after the other, in the order in which they came, also while the stores are
/// opening: else a stop could overtake the start before it, and the loop would play on without the
/// study app. That holds for one access and its copies. So make one, keep it in a constant and
/// register that, as `add(dependency:)` may ask for its argument again for each action.
///
/// An action waits at most 30 seconds for the tracker, and then fails. A start is over with that. A
/// stop isn't: it is still done when the tracker comes, but never ends a session that was started after
/// it, also not one that a button in the app has started.
public struct TrackerAccess: Sendable {
    private let line: ActionLine

    /// Creates an access.
    ///
    /// - Parameter tracker: Gives the one tracker of the app, and opens the stores first if need be.
    ///   It is asked once for each run of an action, as the app may have another tracker after
    ///   everything was deleted, and not at all for a start whose turn comes too late. It may be asked
    ///   again while it still works on an earlier answer.
    public init(_ tracker: @escaping @Sendable () async throws -> SessionTracker) {
        self.init(limit: .seconds(30), tracker)
    }

    init(
        limit: Duration, clock: LimitClock = LimitClock(),
        _ tracker: @escaping @Sendable () async throws -> SessionTracker
    ) {
        line = ActionLine(limit: limit, clock: clock, tracker)
    }

    /// One run, in its turn. It goes on if iOS gives up on the action, and nothing keeps the tracker
    /// after it.
    func run(_ action: StudyAction) async throws { try await line.run(action) }
}

/// What an action in Shortcuts asks for.
enum StudyAction: Sendable {
    case start(StudyApp)
    case stop(StudyApp)
}

/// The actions, one after the other.
private actor ActionLine {
    /// The tracker didn't come in time.
    private struct TooLate: Error {}

    private let limit: Duration
    private let clock: LimitClock
    private let tracker: @Sendable () async throws -> SessionTracker

    private var last: Task<Void, Never>?
    private var arrived = 0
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

    func run(_ action: StudyAction) async throws {
        arrived += 1
        let number = arrived
        let arrival = clock.now()
        let deadline = arrival + limit
        let ticket = Ticket()
        let turn = Task { [last] in
            await last?.value
            try await serve(action, number, ticket, since: arrival, until: deadline)
        }
        last = Task { _ = await turn.result }
        if let result = await within(until: deadline, on: clock, { await turn.result }) {
            return try result.get()
        }
        if ticket.expire() { throw TooLate() }
        // It has the tracker, and what that does has limits of its own.
        try await turn.value
    }

    private func serve(
        _ action: StudyAction, _ number: Int, _ ticket: Ticket,
        since arrival: ContinuousClock.Instant, until deadline: ContinuousClock.Instant
    ) async throws {
        var end = deadline
        switch action {
        case .start: guard clock.now() < deadline else { throw TooLate() }
        // It waited for the others, not for the tracker, which may be there at once.
        case .stop: end = max(end, clock.now() + .seconds(1))
        }
        let answer = await within(until: end, on: clock) { [tracker] in
            await Self.result { try await tracker() }
        } late: { answer in
            guard case .stop(let app) = action, let tracker = try? answer.get() else { return }
            await self.stopLate(app, number, since: arrival, tracker)
        }
        guard let tracker = try answer?.get() else { throw TooLate() }
        // Both: the timer that ends the ticket may be late, if the app was suspended.
        let isInTime = clock.now() < deadline && ticket.begin()
        switch action {
        case .start(let app):
            guard isInTime else { throw TooLate() }
            newestStart = number
            // An action can't know whether music plays, and over music the sound is right either way.
            try await tracker.start(app: app, mode: .overMusic, asked: arrival)
        case .stop(let app):
            try await tracker.stop(app: app, lateSince: isInTime ? nil : arrival)
        }
    }

    /// Does a stop whose tracker came too late, after all that waits now. Until then it doesn't keep
    /// the tracker: after "Delete everything" that has to go, and with it there is nothing to stop.
    private func stopLate(
        _ app: StudyApp, _ number: Int, since arrival: ContinuousClock.Instant,
        _ tracker: SessionTracker
    ) {
        last = Task { [last, weak tracker] in
            await last?.value
            // A newer start has ended everything already, and its own session must go on.
            guard newestStart < number else { return }
            // Its error was reported already. An end that isn't saved stays noted.
            try? await tracker?.stop(app: app, lateSince: arrival)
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

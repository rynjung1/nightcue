import Foundation
import NightcueCore

/// Starts, continues and ends study sessions, and their sound.
///
/// Every end stops the sound first and saves the end after that, so a store that throws can't leave
/// a loop playing. Such an end is kept in memory, and the next ``check()``, ``stop(app:)``,
/// ``settle()`` or ``start(app:mode:)`` saves it.
///
/// Make only one for each store and player. Its calls run one after the other, also while the player
/// waits for headphones.
public actor SessionTracker {
    /// How often to call ``check()`` while a session is going on.
    public static let checkInterval: Duration = .seconds(15)

    /// With a longer time between two checks, a lock may have been missed.
    private static let longestGap: Duration = .seconds(60)
    /// A loop that changes headphones is silent for less than this (`StudySoundPlayer`).
    private static let longestSilence: Duration = .seconds(2)

    /// The session that this start of the app has begun or continued.
    private struct Running {
        let session: StudySession
        /// Whether its sound started. Without it nothing keeps the app awake to see a lock.
        var hasLoop = false
        /// Whether all of it was watched before this part, if it was continued.
        let wasWatched: Bool
        /// The last moment it was seen going on, on both clocks.
        var seen: Date
        var checked: ContinuousClock.Instant
        /// Since when each look found the loop silent.
        var silentSince: ContinuousClock.Instant?
        /// Whether something may have been missed. Then `seen` stays as it is.
        var isLost = false

        var isWatched: Bool { hasLoop && wasWatched && !isLost }
    }

    /// An end that the store may not have yet.
    private struct End {
        let id: UUID
        let time: Date
        let isConfirmed: Bool
    }

    /// One moment, on both clocks, and whether the loop was playing.
    private struct Look {
        let time: Date
        let uptime: ContinuousClock.Instant
        let isPlaying: Bool
    }

    private let subjects: any SubjectStore
    private let sessions: any StudySessionStore
    private let player: any StudySoundPlayer
    private let clock: any NightcueClock
    private let uptime: @Sendable () -> ContinuousClock.Instant
    private let calendar: Calendar
    private let turns = Turns()

    private var running: Running?
    private var unsaved: [End] = []
    /// What only this start of the app knows of its sessions: when each first started, on the clock
    /// that nobody can set, and whether all of it was watched.
    private var known: [UUID: (start: ContinuousClock.Instant, wasWatched: Bool)] = [:]

    /// Creates a tracker. It does nothing until it is called.
    ///
    /// - Parameters:
    ///   - subjects: The subjects to guess from.
    ///   - sessions: Where sessions are kept.
    ///   - player: Plays the study loop.
    ///   - clock: The clock on the wall, which can be set. Sessions are saved with its times.
    ///   - uptime: A clock that can't be set, for the 2-hour limit and the time between checks. It
    ///     has to go on while the phone sleeps.
    ///   - calendar: Has the time zone for the class times.
    public init(
        subjects: any SubjectStore, sessions: any StudySessionStore, player: any StudySoundPlayer,
        clock: any NightcueClock,
        uptime: @escaping @Sendable () -> ContinuousClock.Instant = { ContinuousClock.now },
        calendar: Calendar = .autoupdatingCurrent
    ) {
        self.subjects = subjects
        self.sessions = sessions
        self.player = player
        self.clock = clock
        self.uptime = uptime
        self.calendar = calendar
    }

    // MARK: Calls

    /// Ends whatever is open, and then continues the last session or begins a new one, with the
    /// sound of its subject.
    ///
    /// Without a subject or without headphones the session goes on in silence. Throws only if a store
    /// does; then nothing is playing and no session is running.
    ///
    /// - Returns: The session as it is running, so without an end.
    @discardableResult
    public func start(app: StudyApp, mode: ListeningMode) async throws -> StudySession {
        try await turns.run { try await self.startNow(app: app, mode: mode) }
    }

    /// Ends the session that is running, or else the last one that is open in the store.
    ///
    /// - Parameter app: The app that was closed. If the session belongs to another app, nothing
    ///   changes: iOS may tell that one app closed only after the next has opened. Nil ends any.
    public func stop(app: StudyApp?) async throws {
        try await turns.run { try await self.stopNow(app: app) }
    }

    /// Looks whether the session still goes on, and ends it after 2 hours. Call it every
    /// ``checkInterval`` while the app is awake.
    public func check() async throws {
        try await turns.run { try await self.checkNow() }
    }

    /// Stops the loop and ends every open session, none of them confirmed. For Start Night.
    public func settle() async throws {
        try await turns.run { try await self.settleNow() }
    }

    /// Sorts the sessions of a range. It only reads: it neither ends a session nor stops a sound.
    ///
    /// It waits its turn like every call, so it can wait for a start, and that for headphones. Show
    /// a screen without waiting for it.
    ///
    /// - Parameters:
    ///   - from: The beginning of the range, included.
    ///   - to: The end of the range, excluded.
    public func overview(from: Date, to: Date) async throws -> SessionOverview {
        try await turns.run { try await self.overviewNow(from: from, to: to) }
    }

    // MARK: Each call, in its turn

    private func startNow(app: StudyApp, mode: ListeningMode) async throws -> StudySession {
        let look = await lookNow()
        await endRunning(look, isStop: false)
        try await saveEnds()
        let earlier = try await endLeftovers()
        let subjects = try await subjects.all()

        var session: StudySession
        var isNew = false
        var wasWatched = true
        if let last = SessionRules.sessionToContinue(app: app, at: look.time, in: earlier),
            !isOver(last.id, at: look.uptime)
        {
            session = last
            wasWatched = last.endConfirmed || known[last.id]?.wasWatched == true
            // If the app ended now, the old end must not pass for the real one.
            if last.endConfirmed, let end = last.end {
                try await sessions.finish(last.id, at: end, confirmed: false)
            }
            session.end = nil
            session.endConfirmed = false
        } else {
            session = try await sessions.begin(app: app, mode: mode, at: look.time)
            isNew = true
        }
        // Also for a continued one that has none: a guess may work now, or couldn't be saved before.
        if session.subjectID == nil,
            let guess = SubjectGuess.subject(
                for: app, at: look.time, subjects: subjects, sessions: earlier, calendar: calendar)
        {
            try await assign(guess, to: &session, isNew: isNew)
        }
        if known[session.id] == nil {
            let used = max(0, look.time.timeIntervalSince(session.start))
            known[session.id] = (look.uptime - .seconds(used), wasWatched)
        }

        var new = Running(
            session: session, wasWatched: wasWatched, seen: look.time, checked: look.uptime)
        if let subject = subjects.first(where: { $0.id == session.subjectID }) {
            // Without headphones it throws, and then nothing is playing.
            new.hasLoop =
                (try? await player.start(signature: subject.signatureID, mode: mode)) != nil
        }
        running = new
        return session
    }

    private func stopNow(app: StudyApp?) async throws {
        if let running {
            if let app, app != running.session.app { return try await saveEnds() }
            await endRunning(await lookNow(), isStop: true)
            return try await saveEnds()
        }
        // No session of this start of the app is running, so no loop belongs to one.
        await player.stop()
        try await saveEnds()
        let open = try await allSessions().filter { $0.end == nil }
        guard let last = open.max(by: StudySession.startsEarlier),
            app == nil || app == last.app
        else { return }
        let now = clock.now
        let age = now.timeIntervalSince(last.start)
        let isConfirmed = last.app.isAwayFromPhone && (0..<SessionRules.limit).contains(age)
        note(End(id: last.id, time: isConfirmed ? now : last.start, isConfirmed: isConfirmed))
        try await saveEnds()
    }

    private func checkNow() async throws {
        if let id = running?.session.id {
            let look = await lookNow()
            if isOver(id, at: look.uptime) {
                await endRunning(look, isStop: false)
            } else {
                observe(look)
            }
        }
        try await saveEnds()
    }

    private func settleNow() async throws {
        await endRunning(await lookNow(), isStop: false)
        try await saveEnds()
        _ = try await endLeftovers()
    }

    private func overviewNow(from: Date, to: Date) async throws -> SessionOverview {
        let look = await lookNow()
        var all = try await sessions.sessions(from: .distantPast, to: to)
        var (playing, silent): (UUID?, Set<UUID>) = (nil, [])
        if let running {
            let id = running.session.id
            // The store still has the old end of a session that was continued.
            if let index = all.firstIndex(where: { $0.id == id }) {
                all[index].end = nil
                all[index].endConfirmed = false
            }
            if !isOver(id, at: look.uptime) {
                if !running.hasLoop { silent = [id] } else if look.isPlaying { playing = id }
            }
        }
        return SessionOverview(
            of: all, from: from, to: to, now: look.time, playing: playing, silent: silent)
    }

    // MARK: Watching

    private func lookNow() async -> Look {
        let isPlaying = await player.isPlaying
        return Look(time: clock.now, uptime: uptime(), isPlaying: isPlaying)
    }

    /// Whether 2 hours have passed since a session first started. False for one of an earlier start
    /// of the app, whose age only the clock on the wall can tell.
    private func isOver(_ id: UUID, at uptime: ContinuousClock.Instant) -> Bool {
        guard let start = known[id]?.start else { return false }
        return uptime - start >= .seconds(SessionRules.limit)
    }

    /// Moves the last moment at which the session was seen, unless something may have been missed.
    private func observe(_ look: Look) {
        guard var now = running else { return }
        if look.uptime - now.checked > Self.longestGap { now.isLost = true }
        now.checked = look.uptime
        if now.hasLoop && !look.isPlaying {
            let since = now.silentSince ?? look.uptime
            now.silentSince = since
            if look.uptime - since >= Self.longestSilence { now.isLost = true }
        } else {
            now.silentSince = nil
            if !now.isLost { now.seen = look.time }
        }
        running = now
    }

    // MARK: Ending

    /// Ends the running session, if there is one, and stops the sound in any case: a loop that waits
    /// for other headphones is silent, and would come back.
    private func endRunning(_ look: Look, isStop: Bool) async {
        observe(look)
        if let running {
            let id = running.session.id
            known[id]?.wasWatched = running.isWatched
            let isConfirmed = isStop && isEndCertain(running, look)
            // With a clock that was set back, the time may be before the start.
            let time = max(isConfirmed ? look.time : running.seen, running.session.start)
            note(End(id: id, time: time, isConfirmed: isConfirmed))
            self.running = nil
        }
        await player.stop()
    }

    /// Whether a stop at this moment is the real end.
    private func isEndCertain(_ running: Running, _ look: Look) -> Bool {
        let session = running.session
        guard let start = known[session.id]?.start, !isOver(session.id, at: look.uptime) else {
            return false
        }
        // If the clock on the wall was set meanwhile, its time is no end for this start.
        let age = Duration.seconds(look.time.timeIntervalSince(session.start))
        let used = look.uptime - start
        guard age >= .zero, max(age, used) - min(age, used) <= Self.longestGap else {
            return false
        }
        return session.app.isAwayFromPhone || (running.isWatched && look.isPlaying)
    }

    private func note(_ end: End) {
        unsaved.removeAll { $0.id == end.id }
        unsaved.append(end)
    }

    /// Saves the ends that the store doesn't have. One that can't be saved doesn't hold up the
    /// others; it stays noted, and the first error is thrown.
    private func saveEnds() async throws {
        var firstError: (any Error)?
        for end in unsaved {
            do {
                try await sessions.finish(end.id, at: end.time, confirmed: end.isConfirmed)
            } catch StoreError.notFound {
                // Deleted meanwhile, so there is nothing left to end.
            } catch {
                firstError = firstError ?? error
                continue
            }
            unsaved.removeAll { $0.id == end.id }
        }
        if let firstError { throw firstError }
    }

    /// Ends the open sessions in the store, which are from before this start of the app. Nobody saw
    /// how they went on, so each ends at its start.
    ///
    /// - Returns: All sessions, as they are after that.
    private func endLeftovers() async throws -> [StudySession] {
        var all = try await allSessions()
        for index in all.indices where all[index].end == nil {
            let session = all[index]
            note(End(id: session.id, time: session.start, isConfirmed: false))
            all[index].end = session.start
        }
        try await saveEnds()
        return all
    }

    // MARK: The store

    private func allSessions() async throws -> [StudySession] {
        try await sessions.sessions(from: .distantPast, to: .distantFuture)
    }

    /// Saves a guess. If that fails the start fails, so the session must not stay open: a new one
    /// ends at its start, and one that was continued has its old end in the store.
    private func assign(
        _ guess: SubjectID, to session: inout StudySession, isNew: Bool
    ) async throws {
        do {
            try await sessions.assign(subject: guess, to: session.id, confirmed: false)
        } catch {
            if isNew {
                note(End(id: session.id, time: session.start, isConfirmed: false))
            }
            throw error
        }
        session.subjectID = guess
        session.subjectConfirmed = false
    }
}

extension StudyApp {
    /// Whether it is studied away from this phone, which may then be locked meanwhile.
    fileprivate var isAwayFromPhone: Bool { self == .paper || self == .goodNotes }
}

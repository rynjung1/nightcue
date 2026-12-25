import Foundation
import NightcueCore

/// Starts, continues and ends study sessions, and their sound.
///
/// Every end stops the sound first and saves the end after that, so a store that throws can't leave
/// a loop playing. Such an end is kept in memory, and the next ``check()``, ``stop(app:)``,
/// ``settle()`` or ``start(app:mode:)`` saves it.
///
/// Whatever Ryan says about the end or the subject of a session goes through ``confirmEnd(of:at:)``
/// and ``confirm(subject:for:)``, never straight to the store: the tracker may still hold an end of
/// its own, and would replace the answer with it.
///
/// While a session is running or an end waits to be saved, it calls ``check()`` by itself, so that no
/// loop outlasts the 2 hours. This doesn't keep the app awake, nor the tracker: let go of it, and the
/// checks are over. So call ``settle()`` before that, as the sound doesn't stop by itself.
///
/// A session that can't be read is an error only where it counts: in the range of an overview, and in
/// the last 3 hours. An older one is left out with its week, and nothing more than 12 weeks older is
/// read.
///
/// It waits at most 7 seconds for the player to start, 2 for it to stop and 2 for whether it plays, as
/// it asks that twice, for 1 second each.
/// After that the session goes on in silence, and a loop that comes later is stopped.
///
/// Make only one for each store and player, and keep it for as long as the app runs. Its calls run one after the other, also while the player
/// waits for headphones.
public actor SessionTracker {
    /// How long the tracker sleeps between two checks of its own.
    public static let checkInterval: Duration = .seconds(15)

    /// With a longer time between two checks, a lock may have been missed.
    private static let longestGap: Duration = .seconds(60)
    /// A loop that changes headphones is silent for less than this (`StudySoundPlayer`).
    private static let longestSilence: Duration = .seconds(2)
    /// A session that began in silence gets no sound from this long after its start. Its end may have
    /// been missed, and a question answered in bed must not start a sound.
    private static let latestFirstSound: Duration = .seconds(10 * 60)
    /// After this, waiting for its turn included, a call comes too late to start a sound or to confirm
    /// an end: iOS may have suspended the app meanwhile, for hours.
    private static let longestWay: Duration = .seconds(30)

    /// What decides about continuing and stopping is younger than this, so there every session has to
    /// be readable.
    private static let latest: TimeInterval = 3 * 60 * 60
    private static let week: TimeInterval = 7 * 24 * 60 * 60
    private static let weeksBefore = 12

    /// The session that this start of the app has begun or continued.
    private struct Running {
        var session: StudySession
        /// How it was started this time. The store keeps how it was started first.
        let mode: ListeningMode
        /// When it was started this time.
        let started: ContinuousClock.Instant
        /// When that was asked for. The start may have waited since.
        let asked: ContinuousClock.Instant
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
        /// When the session started; nil if only the store knows.
        let start: Date?
        let time: Date
        let isConfirmed: Bool

        /// Whether an end isn't before the start. Not `>=` on dates, which a time that isn't a number
        /// passes.
        static func isPossible(_ end: Date, from start: Date) -> Bool {
            end.timeIntervalSince(start) >= 0
        }

        /// For a session that nobody saw going on.
        static func atStart(of session: StudySession) -> End {
            End(id: session.id, start: session.start, time: session.start, isConfirmed: false)
        }
    }

    /// One moment, on both clocks, and whether the loop was playing.
    private struct Look {
        let time: Date
        let uptime: ContinuousClock.Instant
        let isPlaying: Bool
    }

    private let subjects: any SubjectStore
    private let sessions: any StudySessionStore
    let player: PatientPlayer
    private let clock: any NightcueClock
    private let uptime: @Sendable () -> ContinuousClock.Instant
    private let calendar: Calendar
    private let sleep: @Sendable (Duration) async throws -> Void
    private let turns = Turns()

    private var running: Running?
    private var unsaved: [End] = []
    /// Whether the tracker checks by itself. True whenever a session is running or an end waits.
    private var isWatching = false
    /// The sessions that Ryan gave the end of. None of them is continued. After a new start of the
    /// app one can be, within 2 minutes of its end: the store doesn't say who gave an end.
    private var answered: Set<UUID> = []
    /// The sessions begun since the last ``settle()``; nil before the first. Only these are continued
    /// after it, as the plan for the night may already count the others.
    private var begunSinceSettling: Set<UUID>?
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
    ///   - uptime: A clock that can't be set, for the 2-hour limit, the time between checks and the
    ///     limits for the player. It has to go on while the phone sleeps.
    ///   - calendar: Has the time zone for the class times.
    ///   - sleep: Waits between two checks. Nil waits on the clock that goes on while the phone
    ///     sleeps, so that a check is due at once when a suspended app goes on.
    public init(
        subjects: any SubjectStore, sessions: any StudySessionStore, player: any StudySoundPlayer,
        clock: any NightcueClock,
        uptime: @escaping @Sendable () -> ContinuousClock.Instant = { ContinuousClock.now },
        calendar: Calendar = .autoupdatingCurrent,
        sleep: (@Sendable (Duration) async throws -> Void)? = nil
    ) {
        self.init(
            subjects: subjects, sessions: sessions, player: player, clock: clock,
            limits: LimitClock(uptime: uptime), calendar: calendar, sleep: sleep)
    }

    /// - Parameter limits: Gives `uptime` too, and the timers for the player.
    init(
        subjects: any SubjectStore, sessions: any StudySessionStore, player: any StudySoundPlayer,
        clock: any NightcueClock, limits: LimitClock, calendar: Calendar,
        sleep: (@Sendable (Duration) async throws -> Void)? = nil
    ) {
        self.subjects = subjects
        self.sessions = sessions
        self.player = PatientPlayer(player, clock: limits)
        self.clock = clock
        uptime = limits.now
        self.calendar = calendar
        self.sleep = sleep ?? Self.realSleep
    }

    // MARK: Calls

    /// Ends whatever is open, and then continues the last session or begins a new one, with the
    /// sound of its subject.
    ///
    /// Without a subject or without headphones the session goes on in silence. Throws only if a store
    /// does; then nothing is playing and no session is running.
    ///
    /// It also goes on in silence if more than 30 seconds have passed since the call, for example
    /// because iOS suspended the app: nobody expects the sound any more.
    ///
    /// A button in the app goes through ``TrackerAccess``, so that it keeps its place among the actions
    /// from Shortcuts.
    ///
    /// - Returns: The session as it is running, so without an end.
    @discardableResult
    public func start(app: StudyApp, mode: ListeningMode) async throws -> StudySession {
        try await start(app: app, mode: mode, asked: uptime())
    }

    /// - Parameter asked: When Ryan asked for it, on the clock of `uptime`. The 30 seconds count from
    ///   then, and it decides which stops are older.
    @discardableResult
    func start(
        app: StudyApp, mode: ListeningMode, asked: ContinuousClock.Instant
    ) async throws -> StudySession {
        try await turns.run { try await self.startNow(app: app, mode: mode, asked: asked) }
    }

    /// Ends the session that is running, or else the last one that is open in the store.
    ///
    /// Throws if its end can't be saved, or if the last hours can't be read. With nothing to end, an
    /// older end that can't be saved is no error: the next call tries again.
    ///
    /// If more than 30 seconds have passed since the call, for example because iOS suspended the app,
    /// the end isn't confirmed: nobody knows when it was.
    ///
    /// - Parameter app: The app that was closed. If the session belongs to another app, nothing
    ///   changes: iOS may tell that one app closed only after the next has opened. Nil ends any.
    public func stop(app: StudyApp?) async throws {
        try await stop(app: app, asked: uptime(), isLate: false)
    }

    /// - Parameters:
    ///   - asked: When the app was closed, at the latest, on the clock of `uptime`. The 30 seconds count
    ///     from then. If the stop is late, a session that was asked for after it goes on.
    ///   - isLate: Whether the stop is known to be late already.
    func stop(app: StudyApp?, asked: ContinuousClock.Instant, isLate: Bool) async throws {
        try await turns.run { try await self.stopNow(app: app, asked: asked, isLate: isLate) }
    }

    /// Looks whether the session still goes on, and ends it after 2 hours. The tracker calls it by
    /// itself, about every ``checkInterval`` while the app is awake; calling it more often is fine.
    public func check() async throws {
        try await turns.run { try await self.checkNow() }
    }

    /// Stops the loop and ends every open session, none of them confirmed. For Start Night. It tries
    /// each one, and then throws the first error; the sound is off in any case. A session of the last 3 hours
    /// that can't be read is such an error too, an older one isn't.
    ///
    /// No session from before is continued after it, also if it throws: a start begins a new one, so
    /// the plan for the night stays true. That lasts until the app is started again. A session begun
    /// after settling may still be continued.
    public func settle() async throws {
        try await turns.run { try await self.settleNow() }
    }

    /// Saves the end that Ryan gave. Nobody gives an end while they go on, so if the session is
    /// running it is over, and its sound stops.
    ///
    /// Throws `StoreError.endBeforeStart` or `StoreError.notFound`, and then changes nothing. After
    /// any other error the answer is kept, and the next call saves it.
    public func confirmEnd(of session: UUID, at time: Date) async throws {
        try await turns.run { try await self.confirmEndNow(of: session, at: time) }
    }

    /// Saves the subject that Ryan chose, and plays its sound if the session is running.
    ///
    /// A session that began in silence gets its sound only in the first 10 minutes after its last
    /// start. A loop that has stopped by itself doesn't come back. Without headphones nothing plays, and that
    /// is no error. Nor does it start a sound if more than 30 seconds have passed since the call; a loop
    /// of another subject is stopped even then. Throws `StoreError.notFound` for a subject or session that doesn't exist. If it
    /// throws, nothing has changed.
    public func confirm(subject: SubjectID, for session: UUID) async throws {
        let asked = uptime()
        try await turns.run {
            try await self.confirmNow(subject: subject, for: session, asked: asked)
        }
    }

    /// Sorts the sessions of a range. It only reads: it neither ends a session nor stops a sound.
    /// Throws if a session of the range can't be read. One without an end from before the range is
    /// left out if its week can't be read, but never the one that this start of the app is running.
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

    /// Whether a call has been on its way for too long.
    private func isLate(_ asked: ContinuousClock.Instant) -> Bool { lateness(asked)() }

    /// The same question for later, to be asked right before the player is called.
    private func lateness(_ asked: ContinuousClock.Instant) -> @Sendable () -> Bool {
        { [uptime] in uptime() - asked > Self.longestWay }
    }

    private func startNow(
        app: StudyApp, mode: ListeningMode, asked: ContinuousClock.Instant
    ) async throws -> StudySession {
        let look = await lookNow()
        await endRunning(look, isStop: false)
        try await saveEnds()
        var earlier = try await latestSessions(at: look.time)
        let before = await sessionsBefore(look.time - Self.latest)
        earlier += before.found
        noteLeftovers(in: &earlier)
        try await saveEnds()
        let subjects = try await subjects.all()

        var session: StudySession
        var isNew = false
        var wasWatched = true
        if let last = SessionRules.sessionToContinue(app: app, at: look.time, in: earlier),
            !isOver(last.id, at: look.uptime), !answered.contains(last.id),
            begunSinceSettling?.contains(last.id) != false
        {
            session = last
            wasWatched = last.endConfirmed || known[last.id]?.wasWatched == true
        } else {
            session = try await sessions.begin(app: app, mode: mode, at: look.time)
            isNew = true
            begunSinceSettling?.insert(session.id)
        }
        // What Ryan chose last may be in a part that can't be read. Silence is better than the sound of
        // a subject from before it.
        let complete = earlier.filter {
            $0.startSeconds >= before.completeFrom.timeIntervalSinceReferenceDate
        }
        // Also for a continued one, if its subject was deleted or never known.
        if !subjects.contains(where: { $0.id == session.subjectID }),
            let guess = SubjectGuess.subject(
                for: app, at: look.time, subjects: subjects, sessions: complete, calendar: calendar)
        {
            try await assign(guess, to: &session, isNew: isNew)
        }
        // If the app ended now, the old end must not pass for the real one. This is the last thing that
        // can fail, as a start that fails must leave a confirmed end alone.
        if session.endConfirmed, let end = session.end {
            try await sessions.finish(session.id, at: end, confirmed: false)
        }
        session.end = nil
        session.endConfirmed = false
        if known[session.id] == nil {
            let used = max(0, look.time.timeIntervalSince(session.start))
            known[session.id] = (look.uptime - .seconds(used), wasWatched)
        }

        var new = Running(
            session: session, mode: mode, started: look.uptime, asked: asked,
            wasWatched: wasWatched, seen: look.time, checked: look.uptime)
        if let subject = subjects.first(where: { $0.id == session.subjectID }) {
            // Without headphones, or too late, nothing is playing.
            new.hasLoop = await player.start(
                signature: subject.signatureID, mode: mode, unless: lateness(asked))
        }
        running = new
        watch()
        return session
    }

    private func stopNow(
        app: StudyApp?, asked: ContinuousClock.Instant, isLate: Bool
    ) async throws {
        if let running {
            if let app, app != running.session.app {
                // Nothing to stop, so nothing to report.
                try? await saveEnds()
                return
            }
            if isLate || self.isLate(asked), running.asked > asked {
                // Begun after the app was closed. At the same moment it isn't sure, so it stops.
                try? await saveEnds()
                return
            }
            let look = await lookNow()
            await endRunning(look, isStop: !isLate && !self.isLate(asked))
            return try await saveEnds()
        }
        // No session of this start of the app is running, so no loop belongs to one.
        await player.stop()
        let now = clock.now
        let isLate = isLate || self.isLate(asked)
        var all: [StudySession]
        do {
            all = try await latestSessions(at: now)
        } catch {
            try? await saveEnds()
            throw error
        }
        all += await sessionsBefore(now - Self.latest).found
        // One that has its end already, but not in the store, isn't open.
        let open = all.filter { $0.end == nil && waitingEnd(of: $0) == nil }
        guard let last = open.max(by: StudySession.startsEarlier),
            app == nil || app == last.app
        else {
            // Nothing to stop here either.
            try? await saveEnds()
            return
        }
        let age = now.timeIntervalSince(last.start)
        let isConfirmed =
            !isLate && last.app.isAwayFromPhone && (0..<SessionRules.limit).contains(age)
        let end = isConfirmed ? now : last.start
        // Before any other end is saved: if that fails, this one must not be lost.
        note(End(id: last.id, start: last.start, time: end, isConfirmed: isConfirmed))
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
        begunSinceSettling = []
        let look = await lookNow()
        await endRunning(look, isStop: false)
        var firstError: (any Error)?
        var all: [StudySession] = []
        do { all = try await latestSessions(at: look.time) } catch { firstError = error }
        all += await sessionsBefore(look.time - Self.latest).found
        noteLeftovers(in: &all)
        do { try await saveEnds() } catch { firstError = firstError ?? error }
        if let firstError { throw firstError }
    }

    private func confirmEndNow(of id: UUID, at time: Date) async throws {
        let isRunning = running?.session.id == id
        let start =
            isRunning ? running?.session.start : unsaved.first { $0.id == id }.flatMap(\.start)
        if let start, !End.isPossible(time, from: start) { throw StoreError.endBeforeStart }
        let answer = End(id: id, start: start, time: time, isConfirmed: true)
        if isRunning {
            running = nil
            answered.insert(id)
            note(answer)
            await player.stop()
            return try await saveEnds()
        }
        do {
            try await sessions.finish(id, at: time, confirmed: true)
        } catch let error as StoreError {
            throw error
        } catch {
            answered.insert(id)
            note(answer)
            throw error
        }
        answered.insert(id)
        unsaved.removeAll { $0.id == id }
        // The answer is saved. If another end can't be, that is for the next call to say.
        try? await saveEnds()
    }

    private func confirmNow(
        subject id: SubjectID, for session: UUID, asked: ContinuousClock.Instant
    ) async throws {
        guard let subject = try await subjects.all().first(where: { $0.id == id }) else {
            throw StoreError.notFound
        }
        try await sessions.assign(subject: id, to: session, confirmed: true)
        // The subject is saved. An end that can't be saved now is for the next call to say.
        try? await saveEnds()
        guard running?.session.id == session else { return }

        let look = await lookNow()
        if isOver(session, at: look.uptime) {
            await endRunning(look, isStop: false)
            try? await saveEnds()
            return
        }
        observe(look)
        guard var now = running else { return }
        let isOther = now.session.subjectID != id
        now.session.subjectID = id
        now.session.subjectConfirmed = true
        let isFirstInTime =
            !now.hasLoop && look.uptime - now.started < Self.latestFirstSound
        if (isFirstInTime || (isOther && look.isPlaying)) {
            let isPlaying =
                await player.start(
                    signature: subject.signatureID, mode: now.mode, unless: lateness(asked))
            now.hasLoop = now.hasLoop || isPlaying
        } else if isOther {
            // The old loop may only be changing headphones, and would come back.
            await player.stop()
        }
        running = now
    }

    private func overviewNow(from: Date, to: Date) async throws -> SessionOverview {
        let look = await lookNow()
        var all = try await sessions.sessions(from: from, to: to)
        all += await sessionsBefore(from, latestApart: true).found
        for index in all.indices {
            guard let end = waitingEnd(of: all[index]) else { continue }
            all[index].end = end.time
            all[index].endConfirmed = end.isConfirmed
        }
        var (playing, silent): (UUID?, Set<UUID>) = (nil, [])
        if let running {
            let id = running.session.id
            // The store still has the old end of a session that was continued.
            if let index = all.firstIndex(where: { $0.id == id }) {
                all[index].end = nil
                all[index].endConfirmed = false
            } else {
                // From before the range, in a part that can't be read.
                all.append(running.session)
            }
            if !isOver(id, at: look.uptime) {
                if !running.hasLoop { silent = [id] } else if look.isPlaying { playing = id }
            }
        }
        return SessionOverview(
            of: all, from: from, to: to, now: look.time, playing: playing, silent: silent)
    }

    // MARK: Watching

    /// Checks by itself from now on, if it doesn't already. Called whenever a session is running or an
    /// end is noted. The task holds the tracker only during a check.
    private func watch() {
        guard !isWatching else { return }
        isWatching = true
        Task { [weak self, sleep] in
            repeat {
                do {
                    try await sleep(Self.checkInterval)
                } catch {
                    // The loop has to keep its limit, so the watch goes on, and without a pause it
                    // would never rest. This sleep only fails in a cancelled task, and nothing
                    // cancels this one.
                    try? await Self.realSleep(Self.checkInterval)
                }
            } while await self?.checkAndGoOn() == true
        }
    }

    /// Waits on the clock that goes on while the phone sleeps.
    @Sendable private static func realSleep(_ time: Duration) async throws {
        try await Task.sleep(for: time, clock: .continuous)
    }

    /// One check of the watch, and whether another is needed.
    private func checkAndGoOn() async -> Bool {
        // What it throws is kept in `unsaved`, so the watch goes on.
        try? await check()
        // Decided in one step, without a wait: whoever comes later finds that there is no watch.
        isWatching = running != nil || !unsaved.isEmpty
        return isWatching
    }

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
            let (id, start) = (running.session.id, running.session.start)
            known[id]?.wasWatched = running.isWatched
            let isConfirmed = isStop && isEndCertain(running, look)
            // With a clock that was set back, the time may be before the start.
            let time = max(isConfirmed ? look.time : running.seen, start)
            note(End(id: id, start: start, time: time, isConfirmed: isConfirmed))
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
        guard age >= .zero, age < .seconds(SessionRules.limit),
            max(age, used) - min(age, used) <= Self.longestGap
        else { return false }
        return session.app.isAwayFromPhone || (running.isWatched && look.isPlaying)
    }

    private func note(_ end: End) {
        unsaved.removeAll { $0.id == end.id }
        unsaved.append(end)
        watch()
    }

    /// The end that a session has, but not in the store yet. Not an answer that couldn't be checked
    /// when it was given and is before the start: the store will refuse it.
    private func waitingEnd(of session: StudySession) -> End? {
        unsaved.first { $0.id == session.id && End.isPossible($0.time, from: session.start) }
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
            } catch StoreError.endBeforeStart {
                // An answer that couldn't be checked when it was given. It will never be accepted.
            } catch {
                firstError = firstError ?? error
                continue
            }
            unsaved.removeAll { $0.id == end.id }
        }
        if let firstError { throw firstError }
    }

    /// Notes an end for each open session in the store, unless it has one already. They are from
    /// before this start of the app and nobody saw how they went on, so each ends at its start.
    ///
    /// - Parameter all: The sessions; gets the ends too.
    private func noteLeftovers(in all: inout [StudySession]) {
        for index in all.indices where all[index].end == nil {
            let session = all[index]
            guard waitingEnd(of: session) == nil else { continue }
            note(.atStart(of: session))
            all[index].end = session.start
        }
    }

    // MARK: The store

    /// The sessions of the last hours, and any that are later, as the clock may have been set back.
    /// Throws if one of them can't be read.
    private func latestSessions(at now: Date) async throws -> [StudySession] {
        try await sessions.sessions(from: now - Self.latest, to: .distantFuture)
    }

    /// The sessions of the 12 weeks before a time, without each step that can't be read. Only for
    /// guessing a subject and for finding sessions without an end.
    ///
    /// Reads them all at once, and only if that fails week by week: each read costs time. A range has
    /// its beginning but not its end, so none is here twice.
    ///
    /// - Parameter latestApart: Whether the last hours are a step of their own. For a time that may lie
    ///   in the middle of a session that is still going on.
    /// - Returns: The sessions, and the time from which none is left out.
    private func sessionsBefore(
        _ time: Date, latestApart: Bool = false
    ) async -> (found: [StudySession], completeFrom: Date) {
        let first = time - Double(Self.weeksBefore) * Self.week
        if let all = try? await sessions.sessions(from: first, to: time) { return (all, first) }
        var starts = (1...Self.weeksBefore).map { time - Double($0) * Self.week }
        if latestApart { starts.insert(time - Self.latest, at: 0) }
        var found: [StudySession] = []
        var completeFrom = time
        var isComplete = true
        var end = time
        for start in starts {
            if let step = try? await sessions.sessions(from: start, to: end) {
                found += step
                if isComplete { completeFrom = start }
            } else {
                isComplete = false
            }
            end = start
        }
        return (found, completeFrom)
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
                note(.atStart(of: session))
            }
            throw error
        }
        session.subjectID = guess
        session.subjectConfirmed = false
    }
}

import Foundation
import NightcueCore

/// Why the ``NightCoordinator`` refused a request.
public enum NightCoordinatorError: Error, Equatable, Sendable {
    /// The app may not use the microphone, so there can be no night.
    case microphoneNotAllowed
    /// The study sound can't play now: Start Night is open, or a night runs. Also for a start that was stopped
    /// before it played, or that waited more than 5 seconds to learn whether an earlier night is still open. The
    /// next start may work then.
    case studySoundNotAllowed
    /// The study sound didn't stop within 10 seconds, so it could still be heard. No night begins then. Once the
    /// player has answered, everything works again.
    case studySoundNotStopped
    /// A hearing check may run only while Start Night is open, and not once the night starts.
    case hearingCheckNotAllowed
    /// The sessions, the subjects or the nights before can't be read, for example because the storage is full.
    case studyDataUnreadable
    /// A night's record wasn't deleted, as it couldn't be remembered first that this night gets no more cues.
    case removalNotRemembered
    /// Deleting one entry takes longer than 30 seconds. It may still happen: look again what is there.
    case removalNotFinished
    /// The coordinator was closed for good, because everything is being deleted.
    case closed
}

/// Starts, runs and ends a night, and keeps every other sound silent around it.
///
/// Only the coordinator may call `beginNight`. The way through Start Night is ``prepare()``, a check with
/// ``hearingCheck``, then ``startNight(noiseLevel:)`` or ``leave()``. Calls that come at the same time are
/// done one after the other, in the order they came.
public actor NightCoordinator {
    /// After this long a night ends by itself.
    private static let longestNight = Duration.seconds(longestNightInSeconds)
    private static let longestNightInSeconds: TimeInterval = 12 * 3_600

    /// How long a deletion may keep every other call waiting.
    private static let longestRemoval = Duration.seconds(30)

    private enum Phase {
        /// No night, and the study sound is allowed.
        case idle
        /// Start Night is open: the study sound is refused, and a night may start.
        case prepared
        /// A night runs.
        case running
    }

    /// The study sound for every other module. Its `start` throws
    /// ``NightCoordinatorError/studySoundNotAllowed`` from ``prepare()`` until the night has ended or
    /// Start Night is left. In a new coordinator it also throws that if an earlier one was gone before its night
    /// was ended, until 12 hours after that night's start, and while nobody can tell: see ``appWasOpened()``. A
    /// start that waits more than 5 seconds for that answer is refused too, even if the answer allows it: iOS may
    /// have suspended the app, and nobody expects the sound any more. Another start may play.
    public nonisolated var studySound: any StudySoundPlayer { studyGate }

    /// The hearing check for every other module. Its `begin` throws
    /// ``NightCoordinatorError/hearingCheckNotAllowed`` unless Start Night is open.
    public nonisolated var hearingCheck: any HearingCheck { checkGate }

    private let engine: any NightAudioEngine
    private let checkGate: HearingCheckGate
    private let studyGate: StudySoundGate
    private let microphoneIsAllowed: @Sendable () async -> Bool
    private let studyData: StudyData
    private let planner: any NightPlanning
    private let maxCueTime: @Sendable () async -> TimeInterval
    private let clock: any NightcueClock
    private let calendar: @Sendable () -> Calendar

    private let sleepSignal: any SleepSignalSource
    private let makeController: @Sendable (NightPlan) -> any CueControlling

    /// The plan of the night that runs, with the cue time that was left at its start; nil without a night.
    public var plan: NightPlan? { night?.plan }
    /// The record of the night that runs, so far; nil without one. It goes on from earlier starts of the same
    /// study day, and tells of their plan and times until this night has played a cue.
    public var record: NightSummary? { night?.summary }
    /// The `plan.night` of each record that isn't saved yet, also while it is being saved. After a night each is
    /// tried again every minute.
    public var unsavedNights: Set<Date> { saver.unsavedNights }
    private var night: RunningNight?
    private let saver: RecordSaver
    /// Ends the night that runs after ``longestNight``.
    private var lastEnd: Task<Void, Never>?
    private let timer: NightTimer
    private let extraTime: (@Sendable () -> @Sendable () -> Void)?
    private let sleepKeeper: SleepKeeper

    private var phase = Phase.idle
    /// `beginNight` was called and hasn't answered yet.
    private var isBeginning = false
    /// A start saves the sleep memory. Its night runs already, but the start still has the turn.
    private var isRemembering = false

    /// How often someone left or ended. A start that sees this change is given up.
    private var dismissals = 0
    /// The deletion that has the turn.
    private var removal: Answer<Void>?
    private let turns = Turns()
    private var isClosed = false

    /// Creates a coordinator without a night. Makes no sound, and calls none of these.
    ///
    /// - Parameters:
    ///   - engine: Plays the night. Nobody else may start or end a night on it.
    ///   - hearingCheck: The real check. Everyone else must use ``hearingCheck`` of the coordinator instead.
    ///   - studySound: The real player. Everyone else must use ``studySound`` of the coordinator instead.
    ///   - microphoneIsAllowed: Whether the app may use the microphone now. It must not ask the user.
    ///   - studyData: What a night is planned from, and where its record is saved.
    ///   - planner: Makes the plan.
    ///   - maxCueTime: The user's setting for the cue time of a night, in seconds. It can only lower the
    ///     plan's own. If the first night of a study day was planned with 0, a higher one counts from the next
    ///     study day on. A sleep that goes on past 04:00 still belongs to the day before.
    ///   - clock: Tells which day it is.
    ///   - sleepMemory: Where the last sleep is remembered, so that a later start can continue it, and whether
    ///     its night is still open.
    ///   - sleepSignal: Makes sleep estimates from the night's microphone levels.
    ///   - makeController: Makes the controller of one night, from its plan with the cue time that is left.
    ///   - calendar: Asked each time, so that a new time zone counts.
    ///   - now: The time by which a level grows old, by which a night saves its record at most once a minute,
    ///     and by which a study start that waited more than 5 seconds for `sleepMemory` is refused. It must also
    ///     run while the phone sleeps.
    ///   - wait: Returns after that time, and throws if the task is cancelled. A night ends by itself with it,
    ///     and an unsaved record is tried again. It must also count while the phone sleeps. Without one, the
    ///     continuous clock counts.
    ///   - extraTime: Asks iOS for time to save the end of a night, and returns what gives that time back.
    ///     Called when a night ends through ``endNight()`` or after 12 hours, while the sound is still on. What
    ///     it returned is called once, when the sound is off and the store has answered, saved or not. The sound
    ///     stays on while this runs, so it must return at once.
    ///   - studySoundLedger: What `studySound` was asked for before. Needed if another coordinator has used
    ///     the same player.
    public init(
        engine: any NightAudioEngine, hearingCheck: any HearingCheck,
        studySound: any StudySoundPlayer,
        microphoneIsAllowed: @escaping @Sendable () async -> Bool,
        studyData: StudyData, planner: any NightPlanning,
        maxCueTime: @escaping @Sendable () async -> TimeInterval, clock: any NightcueClock,
        sleepMemory: SleepMemory, sleepSignal: any SleepSignalSource,
        makeController: @escaping @Sendable (NightPlan) -> any CueControlling,
        calendar: @escaping @Sendable () -> Calendar = { .current },
        now: @escaping @Sendable () -> ContinuousClock.Instant = { .now },
        // Nil, and no async closure or function: with Swift 6.3.3 a call of such a default value could jump to a
        // wrong address, depending on unrelated code.
        wait: (@Sendable (Duration) async throws -> Void)? = nil,
        // Not async: a call that hangs would leave the sound on.
        extraTime: (@Sendable () -> @Sendable () -> Void)? = nil,
        studySoundLedger: StudySoundLedger? = nil
    ) {
        self.engine = engine
        checkGate = HearingCheckGate(check: hearingCheck, now: now)
        studyGate = StudySoundGate(
            player: studySound, ledger: studySoundLedger ?? StudySoundLedger(), now: now
        ) {
            do {
                guard let start = try await sleepMemory.load()?.openNight else { return true }
                // False for a start in the future too, and for one that is no number.
                return clock.now.timeIntervalSince(start) >= Self.longestNightInSeconds
            } catch {
                return false
            }
        }
        self.microphoneIsAllowed = microphoneIsAllowed
        self.studyData = studyData
        timer = NightTimer(wait: wait)
        saver = RecordSaver(store: studyData.nights, now: now, timer: timer)
        self.planner = planner
        self.maxCueTime = maxCueTime
        self.clock = clock
        sleepKeeper = SleepKeeper(memory: sleepMemory, timer: timer)
        self.sleepSignal = sleepSignal
        self.makeController = makeController
        self.calendar = calendar
        self.extraTime = extraTime
    }

    /// Returns the latest nights, oldest first and at most `count`, with a record that isn't saved yet in place
    /// of the store's. Throws what the store throws, so an empty list means that there are no nights.
    public func nights(last count: Int) async throws -> [NightSummary] {
        try await saver.nights(last: count, isolation: self)
    }

    /// Whether a night runs.
    public var isNightRunning: Bool { phase == .running }

    /// Opens Start Night: ends a night that still runs, stops the study sound and refuses it from now on,
    /// finishes a running study session, and reads the study data. Only then a hearing check may begin.
    /// Forgets the level of any check before.
    ///
    /// Throws ``NightCoordinatorError/microphoneNotAllowed`` without the microphone, and
    /// ``NightCoordinatorError/studyDataUnreadable`` if a part of the data can't be read, and
    /// ``NightCoordinatorError/studySoundNotStopped`` if the study sound doesn't stop within 10 seconds. Start
    /// Night is closed then, and a night that ran has ended. Throws `CancellationError`, and changes nothing, if the
    /// task was cancelled before the first change. A later cancellation has no effect, unless it makes the
    /// reading fail: then this throws `CancellationError` too, and Start Night is closed. Throws
    /// ``NightCoordinatorError/closed`` after ``close()``, also if that comes meanwhile and early enough. If it
    /// comes in the last moment, this returns, but Start Night is closed all the same.
    public func prepare() async throws {
        await turns.take()
        defer { turns.pass() }
        let isAllowed = await microphoneIsAllowed()
        // Here and below: what is open already, `close()` closes in its turn.
        if isClosed { throw NightCoordinatorError.closed }
        try Task.checkCancellation()
        let wasIdle = phase == .idle
        // Before the end, which already saves its own.
        saver.tryAgain(isolation: self)
        if phase == .running { await endOnEngine() }
        guard isAllowed else {
            if !wasIdle { await closeStartNight() }
            throw NightCoordinatorError.microphoneNotAllowed
        }
        phase = .prepared
        guard await studyGate.close() else {
            await closeStartNight()
            throw isClosed ? NightCoordinatorError.closed : .studySoundNotStopped
        }
        await checkGate.close()
        // If this throws, the sound is off all the same, and an unfinished session doesn't count. Not again
        // later: that could end a session which began meanwhile.
        try? await studyData.settle()
        do {
            // Only to know before the check that it works. The start reads again.
            _ = try await readStudyData()
        } catch {
            let isCancelled = Task.isCancelled
            await closeStartNight()
            if isClosed { throw NightCoordinatorError.closed }
            throw isCancelled ? CancellationError() : NightCoordinatorError.studyDataUnreadable
        }
        if isClosed { throw NightCoordinatorError.closed }
        await checkGate.open()
    }

    /// Starts the night at the level and on the source of the last completed ``hearingCheck`` since
    /// ``prepare()``. Cancels a check that still runs, and stops the study sound. A level counts for 30
    /// minutes, and is used up once a start has taken it, also if that start then fails.
    ///
    /// Every start is planned from the study data as it is now. Less than 12 hours after the first start of
    /// the last sleep it continues that sleep, unless that was a nap before 18:00 and it is past 18:00 now. A
    /// sleep belongs to the study day it began in, and all sleeps of a study day share one record and one cue
    /// time: this night gets what the earlier cues have left, and with none left it starts all the same. It gets
    /// none if the record was deleted or may have been. A record that was planned without cues counts as such,
    /// also if only the user's setting was 0: raising that counts from the next study day on.
    ///
    /// - Throws ``NightCoordinatorError/closed`` after ``close()``, also if that comes meanwhile and early enough.
    ///   If it comes in the last moment, this returns, but the night is ended all the same.
    /// - Throws `NightAudioError.alreadyRunning`, and leaves the night alone, if one runs. This comes before
    ///   every error below.
    /// - Throws `CancellationError` if ``leave()`` or ``endNight()`` was called, or the task cancelled, after
    ///   this call and before the night had begun. If it came early enough, the engine isn't started at all.
    /// - Throws ``NightCoordinatorError/studyDataUnreadable`` if a part of the data can't be read. Nothing
    ///   has started then, and the level still counts.
    /// - Throws `NightAudioError.hearingCheckNeeded`, and starts nothing, without such a level.
    /// - Throws ``NightCoordinatorError/studySoundNotStopped``, and starts nothing, if the study sound doesn't stop
    ///   within 10 seconds.
    /// - Otherwise throws what the engine throws. That can be
    ///   `alreadyRunning` or `hearingCheckNeeded` too.
    ///
    /// Unless a night was already running, none runs after an error. If Start Night was open it stays open,
    /// unless it was left or ended, and the check can be repeated.
    ///
    /// - Parameter noiseLevel: The level of the pink noise.
    public func startNight(noiseLevel: DBFS) async throws {
        let dismissalsBefore = dismissals
        func isGivenUp() -> Bool { dismissals != dismissalsBefore || Task.isCancelled }
        var givenUp: any Error { isClosed ? NightCoordinatorError.closed : CancellationError() }

        await turns.take()
        defer { turns.pass() }
        if isClosed { throw NightCoordinatorError.closed }
        // First, even for a start that was given up: its caller must not think that no night runs.
        if phase == .running { throw NightAudioError.alreadyRunning }
        if isGivenUp() { throw givenUp }
        guard phase == .prepared else { throw NightAudioError.hearingCheckNeeded }
        // Again, before the level is taken: an answer may have come since `prepare`, or a new day begun.
        let reading: StudyData.Reading
        do {
            reading = try await readStudyData()
        } catch {
            throw isGivenUp() ? givenUp : NightCoordinatorError.studyDataUnreadable
        }
        let cueTimeLimit = await maxCueTime()
        if isGivenUp() { throw givenUp }
        guard let check = await checkGate.closeForNight() else {
            throw isGivenUp() ? givenUp : NightAudioError.hearingCheckNeeded
        }
        let tonight = Tonight(
            reading, planner: planner, ceiling: check.ceiling, cueTimeLimit: cueTimeLimit)
        let isStudySoundOff = await studyGate.close()
        // Again, with no `await` until the engine is called: nothing may sound after someone went back.
        if isGivenUp() || !isStudySoundOff {
            await checkGate.open()
            throw isGivenUp() ? givenUp : NightCoordinatorError.studySoundNotStopped
        }

        var failure: (any Error)?
        // Opened before the night, so that nothing is missed.
        let events = engine.events()
        let levels = engine.micLevels()
        isBeginning = true
        do {
            try await engine.beginNight(
                source: check.source, noiseLevel: noiseLevel, ceiling: check.ceiling)
        } catch {
            failure = error
        }
        isBeginning = false
        if isGivenUp() { failure = givenUp }
        if let failure {
            // Finishes the streams too.
            await endOnEngine()
            phase = .prepared
            await checkGate.open()
            throw failure
        }
        run(tonight, events: events, levels: levels)
        phase = .running
        var sleep = reading.sleep
        sleep.openNight = reading.time
        sleepKeeper.begin(sleep, isolation: self)
        isRemembering = true
        // This app knows its own nights.
        await studyGate.trust()
        await sleepKeeper.finish(isolation: self)
        isRemembering = false
    }

    /// Leaves Start Night without a night: cancels the check and allows the study sound, but starts
    /// nothing. A start that is still going is given up, and the engine is told at once if it is already
    /// starting. Does nothing once the night runs. After ``close()`` the study sound stays refused.
    ///
    /// Also allows the study sound if an earlier start of the app left a night open. Returns once that is
    /// remembered or couldn't be. Nothing else waits for that.
    public func leave() async {
        dismissals += 1
        await leaveInTurn()
        await sleepKeeper.finish(isolation: self)
    }

    private func leaveInTurn() async {
        let isBeginning = isBeginning
        async let atOnce: Void = Self.end(engine, if: isBeginning)
        await turns.take()
        defer { turns.pass() }
        // Over before the turn is, or it could hit the next night.
        await atOnce
        guard phase != .running else { return }
        await closeStartNight()
        await rememberTheEnd()
    }

    /// Ends the night, and Start Night if it is open. No cue is asked for after this call. What
    /// the engine already has isn't waited for, and what becomes of it is the engine's part. Always tells the
    /// engine, even if no night runs, and doesn't wait for another call to do so. Then the study sound is
    /// allowed again, but not started. A night ends by itself 12 hours after its start.
    ///
    /// Returns once the record was saved and the end remembered, or couldn't be, as iOS may stop the app when
    /// the sound is off. Nothing else waits for that, except the end of a next start. A record that couldn't be
    /// saved is kept, and tried again every minute until it is saved or the next night begins.
    ///
    /// After ``close()`` nothing is saved, and the study sound stays refused.
    public func endNight() async {
        dismissals += 1
        // Before the engine is told: iOS may stop the app once the sound is off.
        let giveBack = night.flatMap(askForExtraTime)
        // From here on nothing is asked or played.
        stopNight()
        await endInTurn()
        await saver.finish(isolation: self)
        await sleepKeeper.finish(isolation: self)
        giveBack?()
    }

    /// The user has opened the app, so they are awake: allows the study sound if an earlier start of the app
    /// left a night open. Call it when the app comes to the screen, and never when iOS starts it for an action.
    /// Changes nothing while Start Night is open, while a night runs, or after ``close()``.
    ///
    /// Returns once it is remembered that no night is open, or couldn't be. The sound is allowed before that.
    public func appWasOpened() async {
        guard phase == .idle, !isClosed else { return }
        await rememberTheEnd()
        await sleepKeeper.finish(isolation: self)
    }

    /// Deletes the record of one night that can't be read, once the user has confirmed it. How much cue time that
    /// night had used is lost with the record. So first it is remembered that this night gets no more: every
    /// later start that would have gone on with the record plays the noise, but no cues. An older night takes
    /// nothing from tonight. Works with Start Night open too, which stays open.
    ///
    /// - Throws ``NightCoordinatorError/closed`` after ``close()``, `NightAudioError.alreadyRunning` while a night
    ///   runs. Nothing is changed then, unless ``close()`` came meanwhile.
    /// - Throws `CancellationError`, and deletes nothing, if the task was cancelled before the deletion.
    /// - Throws ``NightCoordinatorError/removalNotRemembered``, and deletes nothing, if that can't be written
    ///   within 10 seconds.
    /// - Throws ``NightCoordinatorError/removalNotFinished`` if `delete` takes longer than 30 seconds, and
    ///   ``NightCoordinatorError/closed`` at once if ``close()`` comes meanwhile. The record may still go then.
    /// - Otherwise throws what `delete` throws.
    ///
    /// After any of the last four the night may get no more cues, though its record is still there.
    ///
    /// - Parameters:
    ///   - night: The record's `plan.night`; nil if nobody can tell. Without it, or if it lies in the future or
    ///     more than 100 years ago, it counts as the present night.
    ///   - delete: Deletes that one record. Every other call but ``close()`` waits for it, so it must not call
    ///     the coordinator.
    public func removeNight(
        _ night: Date?, by delete: @escaping @Sendable () async throws -> Void
    ) async throws {
        await turns.take()
        defer { turns.pass() }
        try checkRemoval()
        let time = clock.now
        let calendar = calendar()
        let isRemembered = await sleepKeeper.remember(
            { known, isUnreadable in
                StudyData.removing(
                    night, from: known, isUnreadable: isUnreadable, at: time, calendar: calendar)
            }, isolation: self)
        if isClosed { throw NightCoordinatorError.closed }
        guard isRemembered else { throw NightCoordinatorError.removalNotRemembered }
        try Task.checkCancellation()
        try await run(delete)
    }

    /// Deletes one study session that can't be read, once the user has confirmed it. Costs no night its cues. Works
    /// with Start Night open too, which stays open.
    ///
    /// Throws ``NightCoordinatorError/closed`` after ``close()``, `NightAudioError.alreadyRunning` while a night
    /// runs, and `CancellationError` if the task was cancelled before the deletion, and deletes nothing then. Throws
    /// ``NightCoordinatorError/removalNotFinished`` and otherwise what `delete` throws, as
    /// ``removeNight(_:by:)`` does.
    ///
    /// - Parameter delete: Deletes that one session.
    public func removeSession(
        by delete: @escaping @Sendable () async throws -> Void
    ) async throws {
        await turns.take()
        defer { turns.pass() }
        try checkRemoval()
        try await run(delete)
    }

    private func checkRemoval() throws {
        if isClosed { throw NightCoordinatorError.closed }
        if phase == .running { throw NightAudioError.alreadyRunning }
        try Task.checkCancellation()
    }

    /// Waits for the deletion, but not for ever. In a task of its own, so that no cancellation cuts it short.
    private func run(_ delete: @escaping @Sendable () async throws -> Void) async throws {
        let removal = Answer<Void>()
        self.removal = removal
        defer { self.removal = nil }
        Task { await self.finish(removal, delete) }
        let limit = Task { await self.giveUp(removal) }
        defer { limit.cancel() }
        try await removal.wait(isolation: self)
    }

    private func finish(
        _ removal: Answer<Void>, _ delete: @Sendable () async throws -> Void
    ) async {
        do {
            try await delete()
            removal.give(.success(()))
        } catch {
            removal.give(.failure(error))
        }
    }

    private func giveUp(_ removal: Answer<Void>) async {
        try? await timer.sleep(for: Self.longestRemoval)
        removal.give(.failure(NightCoordinatorError.removalNotFinished))
    }

    /// The study day that a night which started now would be planned from: the sessions that begin in it are read,
    /// and no others. Changes nothing. If the nights can't be read, it goes by the remembered sleep alone, so ask
    /// again once they can.
    public func studyDay() async -> Range<Date> {
        await sleepKeeper.read(isolation: self)
        let history = (try? await saver.nights(last: 365, isolation: self)) ?? []
        let day = StudyData.sleep(
            at: clock.now, calendar: calendar(), remembered: sleepKeeper.sleep, history: history
        ).day
        return day.start..<max(day.start, day.end)
    }

    /// Closes the coordinator for good, before everything is deleted. Ends the night without saving it, stops
    /// every sound, and drops what couldn't be saved. From now on it refuses every start, check and study
    /// sound, and saves nothing. Returns once a save that was on its way is over, as that one would otherwise
    /// land after the deletion. Work that the engine still holds can keep the stores open for a moment after
    /// that. For a new night the app makes a new coordinator.
    ///
    /// Waits at most 10 seconds for a study sound that doesn't stop, once the calls before this one are done. If it
    /// begins later, it is silenced. Doesn't wait for a deletion of one entry: that one still holds the store.
    public func close() async {
        isClosed = true
        removal?.give(.failure(NightCoordinatorError.closed))
        saver.close()
        sleepKeeper.close()
        dismissals += 1
        stopNight()
        await endInTurn()
        _ = await studyGate.close()
        await saver.finish(isolation: self)
        await sleepKeeper.finish(isolation: self)
    }

    private func endInTurn() async {
        // The engine may already play while a start is going.
        let isBusy = turns.isBusy
        async let atOnce: Void = Self.end(engine, if: isBusy)
        await turns.take()
        defer { turns.pass() }
        // Over before the turn is, or it could hit the next night.
        await atOnce
        await endOnEngine()
        await closeStartNight()
        await rememberTheEnd()
    }

    private static func end(_ engine: any NightAudioEngine, if isNeeded: Bool) async {
        if isNeeded { await engine.endNight() }
    }

    /// Returns what gives the time back; nil if the night is over, as its end has asked already.
    private func askForExtraTime(_ night: RunningNight) -> (@Sendable () -> Void)? {
        night.isOver ? nil : extraTime?()
    }

    /// Stops the night here, without telling the engine.
    private func stopNight() {
        night?.stop(isolation: self)
        lastEnd?.cancel()
        lastEnd = nil
    }

    private func endOnEngine() async {
        stopNight()
        await engine.endNight()
        night = nil
        phase = .idle
    }

    private func closeStartNight() async {
        await checkGate.close()
        phase = .idle
        if !isClosed { await studyGate.open() }
    }

    /// No night is open any more: it was ended or left, or its 12 hours are over. Doesn't wait until that is
    /// written. After ``close()`` it does nothing, or a study sound that waits could still begin.
    private func rememberTheEnd() async {
        guard !isClosed else { return }
        sleepKeeper.end(isolation: self)
        await studyGate.trust()
    }

    // MARK: The running night

    private func run(
        _ tonight: Tonight, events: AsyncStream<AudioEvent>, levels: AsyncStream<MicLevelSample>
    ) {
        let night = RunningNight(
            tonight, engine: engine, clock: clock, controller: makeController(tonight.plan),
            saver: saver)
        let estimates = sleepSignal.estimates(mic: levels, lightsOut: tonight.lightsOut)
        let tasks = [
            Task { await night.read(events, isolation: self) },
            Task { await night.read(estimates, isolation: self) },
            Task { await night.work(isolation: self) },
        ]
        night.begin(tasks, isolation: self)
        self.night = night
        lastEnd = Task { await self.endAfterLongestNight(night) }
    }

    private func endAfterLongestNight(_ night: RunningNight) async {
        do {
            try await timer.sleep(for: Self.longestNight)
        } catch {
            // Cancelled, so the night is over.
            return
        }
        guard !night.isOver else { return }
        // Or the end would cancel this task, which has to finish it.
        lastEnd = nil
        let giveBack = askForExtraTime(night)
        stopNight()
        // A memory that hangs would keep the turn, and the noise on.
        if isRemembering { await engine.endNight() }
        await endInTurn(only: night)
        await saver.finish(isolation: self)
        await sleepKeeper.finish(isolation: self)
        giveBack?()
    }

    private func endInTurn(only night: RunningNight) async {
        await turns.take()
        defer { turns.pass() }
        // Someone may have ended it meanwhile, and opened Start Night or begun another night.
        guard self.night === night else { return }
        await endOnEngine()
        await closeStartNight()
        await rememberTheEnd()
    }

    // MARK: The study data

    private func readStudyData() async throws -> StudyData.Reading {
        await sleepKeeper.read(isolation: self)
        // The planner works out from a year of nights whose turn it is to stay uncued.
        let history = try await saver.nights(last: 365, isolation: self)
        return try await studyData.read(
            at: clock.now, calendar: calendar(), remembered: sleepKeeper.sleep,
            isUnreadable: sleepKeeper.isUnreadable, history: history)
    }
}

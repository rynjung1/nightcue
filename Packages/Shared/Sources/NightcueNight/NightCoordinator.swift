import Foundation
import NightcueCore

/// Why the ``NightCoordinator`` refused a request.
public enum NightCoordinatorError: Error, Equatable, Sendable {
    /// The app may not use the microphone, so there can be no night.
    case microphoneNotAllowed
    /// The study sound can't play now: Start Night is open, or a night runs.
    case studySoundNotAllowed
    /// A hearing check may run only while Start Night is open, and not once the night starts.
    case hearingCheckNotAllowed
    /// The sessions, the subjects or the nights before can't be read, for example because the storage is full.
    case studyDataUnreadable
}

/// Starts and ends a night, and keeps every other sound silent around it.
///
/// Only the coordinator may call `beginNight`. The way through Start Night is ``prepare()``, a check with
/// ``hearingCheck``, then ``startNight(noiseLevel:)`` or ``leave()``. Calls that come at the same time are
/// done one after the other, in the order they came.
public actor NightCoordinator {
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
    /// Start Night is left.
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

    private let sleepMemory: SleepMemory

    /// The plan of the night that runs; nil without one.
    public private(set) var plan: NightPlan?
    /// The record of the night that runs, so far; nil without one. It goes on from earlier starts of the same
    /// night, and keeps their plan and lights-out.
    public private(set) var record: NightSummary?
    /// The last sleep that a night was started for, as far as it is known here.
    private var sleep: SleepStart?

    private var phase = Phase.idle
    /// `beginNight` was called and hasn't answered yet.
    private var isBeginning = false
    /// Opened before the night, so that nothing is missed. The running night reads them.
    private var streams: (events: AsyncStream<AudioEvent>, levels: AsyncStream<MicLevelSample>)?

    /// How often someone left or ended. A start that sees this change is given up.
    private var dismissals = 0
    private let turns = Turns()

    /// Creates a coordinator without a night. Makes no sound, and calls none of these.
    ///
    /// - Parameters:
    ///   - engine: Plays the night. Nobody else may start or end a night on it.
    ///   - hearingCheck: The real check. Everyone else must use ``hearingCheck`` of the coordinator instead.
    ///   - studySound: The real player. Everyone else must use ``studySound`` of the coordinator instead.
    ///   - microphoneIsAllowed: Whether the app may use the microphone now. It must not ask the user.
    ///   - studyData: What a night is planned from.
    ///   - planner: Makes the plan.
    ///   - maxCueTime: The user's setting for the cue time of a night, in seconds. It can only lower the
    ///     plan's own.
    ///   - clock: Tells which day it is.
    ///   - sleepMemory: Where the last sleep is remembered, so that a later start can continue it.
    ///   - calendar: Asked each time, so that a new time zone counts.
    ///   - now: The time by which a level grows old. It must also run while the phone sleeps.
    public init(
        engine: any NightAudioEngine, hearingCheck: any HearingCheck,
        studySound: any StudySoundPlayer,
        microphoneIsAllowed: @escaping @Sendable () async -> Bool,
        studyData: StudyData, planner: any NightPlanning,
        maxCueTime: @escaping @Sendable () async -> TimeInterval, clock: any NightcueClock,
        sleepMemory: SleepMemory,
        calendar: @escaping @Sendable () -> Calendar = { .current },
        now: @escaping @Sendable () -> ContinuousClock.Instant = { .now }
    ) {
        self.engine = engine
        checkGate = HearingCheckGate(check: hearingCheck, now: now)
        studyGate = StudySoundGate(player: studySound)
        self.microphoneIsAllowed = microphoneIsAllowed
        self.studyData = studyData
        self.planner = planner
        self.maxCueTime = maxCueTime
        self.clock = clock
        self.sleepMemory = sleepMemory
        self.calendar = calendar
    }

    /// Whether a night runs.
    public var isNightRunning: Bool { phase == .running }

    /// Opens Start Night: ends a night that still runs, stops the study sound and refuses it from now on,
    /// finishes a running study session, and reads the study data. Only then a hearing check may begin.
    /// Forgets the level of any check before.
    ///
    /// Throws ``NightCoordinatorError/microphoneNotAllowed`` without the microphone, and
    /// ``NightCoordinatorError/studyDataUnreadable`` if a part of the data can't be read. Start Night is
    /// closed then, and a night that ran has ended. Throws `CancellationError`, and changes nothing, if the
    /// task was cancelled before the first change. A later cancellation has no effect, unless it makes the
    /// reading fail: then this throws `CancellationError` too, and Start Night is closed.
    public func prepare() async throws {
        await turns.take()
        defer { turns.pass() }
        let isAllowed = await microphoneIsAllowed()
        try Task.checkCancellation()
        let wasIdle = phase == .idle
        if phase == .running { await endOnEngine() }
        guard isAllowed else {
            if !wasIdle { await closeStartNight() }
            throw NightCoordinatorError.microphoneNotAllowed
        }
        phase = .prepared
        await studyGate.close()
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
            throw isCancelled ? CancellationError() : NightCoordinatorError.studyDataUnreadable
        }
        await checkGate.open()
    }

    /// Starts the night at the level and on the source of the last completed ``hearingCheck`` since
    /// ``prepare()``. Cancels a check that still runs, and stops the study sound. A level counts for 30
    /// minutes, and is used up once a start has taken it, also if that start then fails.
    ///
    /// Every start is planned from the study data as it is now. Less than 12 hours after the first start of
    /// the last sleep it continues that sleep, unless that was a nap before 18:00 and it is past 18:00 now. A
    /// sleep belongs to the study day it began in, and all sleeps of a study day share one record and one cue
    /// time: this night gets what the earlier cues have left, and with none left it starts all the same.
    ///
    /// - Throws `NightAudioError.alreadyRunning`, and leaves the night alone, if one runs. This comes before
    ///   every other error.
    /// - Throws `CancellationError` if ``leave()`` or ``endNight()`` was called, or the task cancelled, after
    ///   this call and before the night had begun. If it came early enough, the engine isn't started at all.
    /// - Throws ``NightCoordinatorError/studyDataUnreadable`` if a part of the data can't be read. Nothing
    ///   has started then, and the level still counts.
    /// - Throws `NightAudioError.hearingCheckNeeded`, and starts nothing, without such a level.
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

        await turns.take()
        defer { turns.pass() }
        // First, even for a start that was given up: its caller must not think that no night runs.
        if phase == .running { throw NightAudioError.alreadyRunning }
        if isGivenUp() { throw CancellationError() }
        guard phase == .prepared else { throw NightAudioError.hearingCheckNeeded }
        // Again, before the level is taken: an answer may have come since `prepare`, or a new day begun.
        let reading: StudyData.Reading
        do {
            reading = try await readStudyData()
        } catch {
            throw isGivenUp() ? CancellationError() : NightCoordinatorError.studyDataUnreadable
        }
        let cueTimeLimit = await maxCueTime()
        if isGivenUp() { throw CancellationError() }
        guard let check = await checkGate.closeForNight() else {
            throw isGivenUp() ? CancellationError() : NightAudioError.hearingCheckNeeded
        }
        let tonight = Tonight(
            reading, planner: planner, ceiling: check.ceiling, cueTimeLimit: cueTimeLimit)
        await studyGate.close()
        // Again, with no `await` until the engine is called: nothing may sound after someone went back.
        if isGivenUp() {
            await checkGate.open()
            throw CancellationError()
        }

        var failure: (any Error)?
        streams = (engine.events(), engine.micLevels())
        isBeginning = true
        do {
            try await engine.beginNight(
                source: check.source, noiseLevel: noiseLevel, ceiling: check.ceiling)
        } catch {
            failure = error
        }
        isBeginning = false
        if isGivenUp() { failure = CancellationError() }
        if let failure {
            // Finishes the streams too.
            await endOnEngine()
            phase = .prepared
            await checkGate.open()
            throw failure
        }
        plan = tonight.plan
        record = tonight.record
        sleep = reading.sleep
        phase = .running
        try? await sleepMemory.save(reading.sleep)
    }

    /// Leaves Start Night without a night: cancels the check and allows the study sound, but starts
    /// nothing. A start that is still going is given up, and the engine is told at once if it is already
    /// starting. Does nothing once the night runs.
    public func leave() async {
        dismissals += 1
        let isBeginning = isBeginning
        async let atOnce: Void = Self.end(engine, if: isBeginning)
        await turns.take()
        defer { turns.pass() }
        // Over before the turn is, or it could hit the next night.
        await atOnce
        guard phase != .running else { return }
        await closeStartNight()
    }

    /// Ends the night, and Start Night if it is open. Always tells the engine, even if no night runs, and
    /// doesn't wait for another call to do so. Then the study sound is allowed again, but not started.
    public func endNight() async {
        dismissals += 1
        // The engine may already play while a start is going.
        let isBusy = turns.isBusy
        async let atOnce: Void = Self.end(engine, if: isBusy)
        await turns.take()
        defer { turns.pass() }
        // Over before the turn is, or it could hit the next night.
        await atOnce
        await endOnEngine()
        await closeStartNight()
    }

    private static func end(_ engine: any NightAudioEngine, if isNeeded: Bool) async {
        if isNeeded { await engine.endNight() }
    }

    private func endOnEngine() async {
        await engine.endNight()
        streams = nil
        plan = nil
        record = nil
        phase = .idle
    }

    private func closeStartNight() async {
        await checkGate.close()
        phase = .idle
        await studyGate.open()
    }

    // MARK: The study data

    private func readStudyData() async throws -> StudyData.Reading {
        if sleep == nil { sleep = try? await sleepMemory.load() }
        return try await studyData.read(at: clock.now, calendar: calendar(), remembered: sleep)
    }
}

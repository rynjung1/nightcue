import NightcueCore

/// Why the ``NightCoordinator`` refused a request.
public enum NightCoordinatorError: Error, Equatable, Sendable {
    /// The app may not use the microphone, so there can be no night.
    case microphoneNotAllowed
    /// The study sound can't play now: Start Night is open, or a night runs.
    case studySoundNotAllowed
    /// A hearing check may run only while Start Night is open, and not once the night starts.
    case hearingCheckNotAllowed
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

    private var phase = Phase.idle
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
    ///   - now: The time by which a level grows old. It must also run while the phone sleeps.
    public init(
        engine: any NightAudioEngine, hearingCheck: any HearingCheck,
        studySound: any StudySoundPlayer,
        microphoneIsAllowed: @escaping @Sendable () async -> Bool,
        now: @escaping @Sendable () -> ContinuousClock.Instant = { .now }
    ) {
        self.engine = engine
        checkGate = HearingCheckGate(check: hearingCheck, now: now)
        studyGate = StudySoundGate(player: studySound)
        self.microphoneIsAllowed = microphoneIsAllowed
    }

    /// Whether a night runs.
    public var isNightRunning: Bool { phase == .running }

    /// Opens Start Night: ends a night that still runs, stops the study sound, and refuses it from now on.
    /// Only then a hearing check may begin. Forgets the level of any check before.
    ///
    /// Throws ``NightCoordinatorError/microphoneNotAllowed`` without the microphone. Start Night is closed
    /// then, and a night that ran has ended. Throws `CancellationError`, and changes nothing, if the task
    /// was cancelled before the first change; a later cancellation has no effect.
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
        await checkGate.open()
    }

    /// Starts the night at the level and on the source of the last completed ``hearingCheck`` since
    /// ``prepare()``. Cancels a check that still runs, and stops the study sound. A level counts for one
    /// start only, also if that fails, and for 30 minutes.
    ///
    /// - Throws `NightAudioError.alreadyRunning`, and leaves the night alone, if one runs. This comes before
    ///   every other error.
    /// - Throws `CancellationError` if ``leave()`` or ``endNight()`` was called, or the task cancelled, after
    ///   this call and before the night had begun. If it came early enough, the engine isn't started at all.
    /// - Throws `NightAudioError.hearingCheckNeeded`, and does nothing, without such a level.
    /// - Otherwise throws what the engine throws. That can be the first or the third error too.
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
        guard phase == .prepared, let check = await checkGate.closeForNight() else {
            throw NightAudioError.hearingCheckNeeded
        }
        await studyGate.close()
        // Again, with no `await` until the engine is called: nothing may sound after someone went back.
        if isGivenUp() {
            await checkGate.open()
            throw CancellationError()
        }

        var failure: (any Error)?
        streams = (engine.events(), engine.micLevels())
        do {
            try await engine.beginNight(
                source: check.source, noiseLevel: noiseLevel, ceiling: check.ceiling)
        } catch {
            failure = error
        }
        if isGivenUp() { failure = CancellationError() }
        if let failure {
            // Finishes the streams too.
            await endOnEngine()
            phase = .prepared
            await checkGate.open()
            throw failure
        }
        phase = .running
    }

    /// Leaves Start Night without a night: cancels the check and allows the study sound, but starts
    /// nothing. A start that is still going is given up. Does nothing once the night runs.
    public func leave() async {
        dismissals += 1
        await turns.take()
        defer { turns.pass() }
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
        phase = .idle
    }

    private func closeStartNight() async {
        await checkGate.close()
        phase = .idle
        await studyGate.open()
    }
}

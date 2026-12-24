import NightcueCore

/// Why the ``NightCoordinator`` refused a request.
public enum NightCoordinatorError: Error, Equatable, Sendable {
    /// The app may not use the microphone, so there can be no night.
    case microphoneNotAllowed
    /// The study sound can't play now: Start Night is open, or a night runs.
    case studySoundNotAllowed
}

/// Starts and ends a night, and keeps every other sound silent around it.
///
/// Only the coordinator may call `beginNight`. The way through Start Night is ``prepare()``, a hearing
/// check, then ``startNight(source:ceiling:noiseLevel:)`` or ``leave()``. Calls that come at the same time
/// are done one after the other, in the order they came.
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
    public nonisolated var studySound: any StudySoundPlayer { gate }

    private let engine: any NightAudioEngine
    private let hearingCheck: any HearingCheck
    private let gate: StudySoundGate
    private let microphoneIsAllowed: @Sendable () async -> Bool

    private var phase = Phase.idle
    /// Opened before the night, so that nothing is missed. The running night reads them.
    private var streams: (events: AsyncStream<AudioEvent>, levels: AsyncStream<MicLevelSample>)?

    private var isBusy = false
    private var waitingForTurn: [CheckedContinuation<Void, Never>] = []

    /// Creates a coordinator without a night. Makes no sound, and calls none of these.
    ///
    /// - Parameters:
    ///   - engine: Plays the night. Nobody else may start or end a night on it.
    ///   - hearingCheck: The check of Start Night, cancelled before a night begins.
    ///   - studySound: The real player. Everyone else must use ``studySound`` of the coordinator instead.
    ///   - microphoneIsAllowed: Whether the app may use the microphone now.
    public init(
        engine: any NightAudioEngine, hearingCheck: any HearingCheck,
        studySound: any StudySoundPlayer,
        microphoneIsAllowed: @escaping @Sendable () async -> Bool
    ) {
        self.engine = engine
        self.hearingCheck = hearingCheck
        gate = StudySoundGate(player: studySound)
        self.microphoneIsAllowed = microphoneIsAllowed
    }

    /// Whether a night runs.
    public var isNightRunning: Bool { phase == .running }

    /// Gets ready for the hearing check: ends a night that still runs, then stops the study sound and
    /// refuses it from now on.
    ///
    /// Throws ``NightCoordinatorError/microphoneNotAllowed`` without the microphone. A night that ran has
    /// ended then too, but otherwise nothing has changed.
    public func prepare() async throws {
        await takeTurn()
        defer { passTurn() }
        let nightRan = phase == .running
        if nightRan { await endOnEngine() }
        guard await microphoneIsAllowed() else {
            if nightRan { await gate.open() }
            throw NightCoordinatorError.microphoneNotAllowed
        }
        phase = .prepared
        await gate.close()
    }

    /// Starts the night, after ``prepare()`` and a completed hearing check. Cancels a check that still
    /// runs, and stops the study sound.
    ///
    /// Throws `NightAudioError.alreadyRunning`, and leaves the night alone, if one runs. Throws
    /// `NightAudioError.hearingCheckNeeded`, and does nothing, without a ``prepare()`` since the last night
    /// or ``leave()``: a new night needs a new ceiling. Otherwise throws what the engine throws; no night
    /// runs then, the study sound stays refused, and the check can be repeated.
    ///
    /// - Parameters:
    ///   - source: Where the sound comes from.
    ///   - ceiling: The level from tonight's hearing check.
    ///   - noiseLevel: The level of the pink noise.
    public func startNight(source: SoundSource, ceiling: DBFS, noiseLevel: DBFS) async throws {
        await takeTurn()
        defer { passTurn() }
        switch phase {
        case .running: throw NightAudioError.alreadyRunning
        case .idle: throw NightAudioError.hearingCheckNeeded
        case .prepared: break
        }
        await hearingCheck.cancel()
        await gate.close()
        streams = (engine.events(), engine.micLevels())
        do {
            try await engine.beginNight(source: source, noiseLevel: noiseLevel, ceiling: ceiling)
        } catch {
            // Finishes the streams too.
            await endOnEngine()
            phase = .prepared
            throw error
        }
        phase = .running
    }

    /// Leaves Start Night without a night: cancels the check and allows the study sound, but starts
    /// nothing. Does nothing while a night runs.
    public func leave() async {
        await takeTurn()
        defer { passTurn() }
        guard phase != .running else { return }
        await hearingCheck.cancel()
        phase = .idle
        await gate.open()
    }

    /// Ends the night, and Start Night if it is open. Always tells the engine, even if no night runs.
    /// Then the study sound is allowed again, but not started.
    public func endNight() async {
        await takeTurn()
        defer { passTurn() }
        await endOnEngine()
        await hearingCheck.cancel()
        await gate.open()
    }

    private func endOnEngine() async {
        await engine.endNight()
        streams = nil
        phase = .idle
    }

    // MARK: One call at a time

    // An actor lets other calls in at every `await`. These two keep them out until a call is done.

    private func takeTurn() async {
        guard isBusy else {
            isBusy = true
            return
        }
        await withCheckedContinuation { waitingForTurn.append($0) }
    }

    private func passTurn() {
        if waitingForTurn.isEmpty {
            isBusy = false
        } else {
            waitingForTurn.removeFirst().resume()
        }
    }
}

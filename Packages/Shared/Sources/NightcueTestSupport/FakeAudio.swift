#if DEBUG

import Foundation
import NightcueCore

/// A sound at the output: which signature, and how loud.
public struct SoundingSound: Equatable, Sendable {
    /// The signature that is sounding.
    public var signature: SignatureID
    /// Its level, as `NightAudioEngine.play` means levels.
    public var level: DBFS

    /// Creates a sound from its parts.
    public init(signature: SignatureID, level: DBFS) {
        self.signature = signature
        self.level = level
    }
}

/// A ``StudySoundPlayer`` that makes no sound and shows what it would be playing.
public final class FakeStudySoundPlayer: StudySoundPlayer {
    /// A call the player received.
    public enum Call: Equatable, Sendable {
        /// A call to `start`.
        case start(signature: SignatureID, mode: ListeningMode)
        /// A call to `stop()`.
        case stop
    }

    private struct State: Sendable {
        var log = CallLog<Call>()
        var playing: SignatureID?
        /// The loop that fell silent and may come back in other headphones.
        var waiting: SignatureID?

        mutating func silence() {
            playing = nil
            waiting = nil
        }
    }

    private let state = Locked(State())

    /// Creates a silent player.
    public init() {}

    /// Every call so far, oldest first, including failed ones.
    public var calls: [Call] { state.withLock { $0.log.calls } }

    /// The signature that is looping now; nil when stopped.
    public var playing: SignatureID? { state.withLock { $0.playing } }

    /// Whether a loop is playing now.
    public var isPlaying: Bool { get async { playing != nil } }

    /// Stops the loop as if it had stopped unseen, for example because the earbuds went out. It
    /// doesn't come back, also if it was waiting for other headphones. Not recorded as a call.
    public func stopByItself() {
        state.withLock { $0.silence() }
    }

    /// Acts as if the output moved to other headphones: the loop falls silent and waits for
    /// ``resumeInOtherHeadphones()``. Not recorded as a call.
    public func switchHeadphones() {
        state.withLock {
            $0.waiting = $0.playing ?? $0.waiting
            $0.playing = nil
        }
    }

    /// Plays the loop again if it still waits after ``switchHeadphones()``. A call to `stop()`, any
    /// `start` and ``stopByItself()`` end the wait. Not recorded as a call.
    public func resumeInOtherHeadphones() {
        state.withLock {
            guard let waiting = $0.waiting else { return }
            $0.playing = waiting
            $0.waiting = nil
        }
    }

    /// Makes the next `start` throw `error`, which leaves nothing playing. Calls to this add up.
    public func failNext(with error: any Error) {
        state.withLock { $0.log.failNext(with: error) }
    }

    /// Starts looping a signature, in place of any other. If it throws, nothing is playing.
    public func start(signature: SignatureID, mode: ListeningMode) async throws {
        try state.withLock {
            $0.silence()
            try $0.log.recordThrowing(.start(signature: signature, mode: mode))
            $0.playing = signature
        }
    }

    /// Stops the loop.
    public func stop() async {
        state.withLock {
            $0.log.record(.stop)
            $0.silence()
        }
    }
}

/// A ``NightAudioEngine`` that makes no sound and is its own test probe.
///
/// Read ``played``, ``soundingLevel`` and ``ceiling`` to see what a sleeper would have heard. Use
/// `send(_:)` to act as the audio system. A cue sounds for 5 s of audio time, or until another replaces
/// it or cues stop. Audio time passes only in ``passAudioTime(_:)``.
public final class FakeNightAudioEngine: NightAudioEngine {
    /// A call the engine received.
    public enum Call: Equatable, Sendable {
        /// A call to `beginNight`.
        case beginNight(source: SoundSource, noiseLevel: DBFS, ceiling: DBFS)
        /// A call to `play`.
        case play(signature: SignatureID, level: DBFS)
        /// A call to `lowerCeiling`.
        case lowerCeiling(byDecibels: Double)
        /// A call to `stopCues()`.
        case stopCues
        /// A call to `endNight()`.
        case endNight
        /// A call to `events()`.
        case events
        /// A call to `micLevels()`.
        case micLevels
    }

    /// A cue as it was played, after clamping.
    public struct PlayedCue: Equatable, Sendable {
        /// The sound played.
        public var signature: SignatureID
        /// The level it started at.
        public var level: DBFS

        /// Creates a cue from its parts.
        public init(signature: SignatureID, level: DBFS) {
            self.signature = signature
            self.level = level
        }
    }

    /// What `beginNight` throws after ``denyMicrophone()``.
    public struct MicrophoneDenied: Error, Equatable, Sendable {
        /// Creates the error.
        public init() {}
    }

    /// How long a cue sounds, in seconds of audio time.
    private static let cueLength = 5.0
    /// The noise is never louder than this, whatever `beginNight` is given.
    private static let loudestNoise = DBFS(value: -30)

    private struct Night: Sendable {
        var ceiling: DBFS
        /// Nil once anything has stopped the noise: it stays off for the rest of the night.
        var noiseLevel: DBFS?
        var sounding: SoundingSound?
        /// How long the sounding cue has played, in seconds of audio time.
        var cueAge = 0.0
        var soundingLevel: DBFS? { sounding?.level }
        var routeChanged = false
    }

    private struct State: Sendable {
        var log = CallLog<Call>()
        var night: Night?
        var played: [PlayedCue] = []
        /// Kept outside `night`: an interruption lasts until it ends, whenever it began.
        var interrupted = false
        /// Whether the output has changed since the last completed hearing check.
        var checkNeeded = false
        var microphoneDenied = false
        /// How many events so far would have cancelled a running hearing check.
        var cancellingEvents = 0
        var eventStreams: [AsyncStream<AudioEvent>.Continuation] = []
        var micStreams: [AsyncStream<MicLevelSample>.Continuation] = []
    }

    private let state = Locked(State())

    /// Creates an engine with no night in progress.
    public init() {}

    /// Every call so far, oldest first, including failed ones.
    public var calls: [Call] { state.withLock { $0.log.calls } }

    /// Every cue played so far, oldest first, over all nights.
    public var played: [PlayedCue] { state.withLock { $0.played } }

    /// The level of the cue sounding now; nil if there is none.
    public var soundingLevel: DBFS? { state.withLock { $0.night?.soundingLevel } }

    /// The cue sounding now; nil if there is none.
    public var sounding: SoundingSound? { state.withLock { $0.night?.sounding } }

    /// The level of the pink noise, at most -30 dBFS; nil if none plays. It plays from `beginNight` until
    /// the output changes, an interruption begins or the night ends, and then stays off until the next
    /// `beginNight`. A night begun during an interruption has none.
    public var noiseLevel: DBFS? { state.withLock { $0.night?.noiseLevel } }

    /// Whether the pink noise is playing.
    public var isNoisePlaying: Bool { noiseLevel != nil }

    /// Whether a real engine would hear the microphone now: during a night, except in an interruption.
    var isCapturing: Bool { state.withLock { $0.night != nil && !$0.interrupted } }

    /// The current ceiling; nil if no night is in progress.
    public var ceiling: DBFS? { state.withLock { $0.night?.ceiling } }

    /// Makes the next throwing call throw `error` and do nothing else. Calls to this add up.
    ///
    /// One exception, from the contract: if `beginNight` throws anything but `.alreadyRunning`, no
    /// night is in progress afterwards, so a night that was running is over.
    public func failNext(with error: any Error) {
        state.withLock { $0.log.failNext(with: error) }
    }

    /// Acts as the audio system: stops and blocks sounds as the contract says, then delivers the event
    /// to every open stream. With or without a night, a route change makes `beginNight` throw
    /// `.hearingCheckNeeded` until a ``FakeHearingCheck`` linked to this engine completes.
    public func send(_ event: AudioEvent) {
        // One lock covers both steps, so no reader can see the event while a cue still sounds.
        state.withLock {
            switch event {
            case .routeChanged:
                $0.night?.sounding = nil
                $0.night?.noiseLevel = nil
                $0.night?.routeChanged = true
                $0.checkNeeded = true
                $0.cancellingEvents += 1
            case .interruptionBegan:
                $0.night?.sounding = nil
                $0.night?.noiseLevel = nil
                $0.interrupted = true
                $0.cancellingEvents += 1
            case .interruptionEnded:
                $0.interrupted = false
            }
            for stream in $0.eventStreams { stream.yield(event) }
        }
    }

    /// Acts as the microphone: delivers the sample, exactly as given, to every open stream.
    public func send(_ sample: MicLevelSample) {
        state.withLock {
            for stream in $0.micStreams { stream.yield(sample) }
        }
    }

    /// Lets audio time pass: a cue that has sounded for 5 s ends. Not recorded as a call.
    public func passAudioTime(_ seconds: Double) {
        state.withLock {
            guard seconds > 0, $0.night?.sounding != nil else { return }
            $0.night?.cueAge += seconds
            if let age = $0.night?.cueAge, age >= Self.cueLength { $0.night?.sounding = nil }
        }
    }

    /// Takes the microphone away for good: from now on, `beginNight` throws ``MicrophoneDenied`` where it
    /// would have started a night. Not recorded as a call.
    public func denyMicrophone() {
        state.withLock { $0.microphoneDenied = true }
    }

    /// Starts a night. Throws `.alreadyRunning`, `.hearingCheckNeeded` or `.invalidLevel`, and
    /// ``MicrophoneDenied`` if none of them applies and the microphone was denied.
    public func beginNight(source: SoundSource, noiseLevel: DBFS, ceiling: DBFS) async throws {
        try state.withLock {
            do {
                try $0.log.recordThrowing(
                    .beginNight(source: source, noiseLevel: noiseLevel, ceiling: ceiling))
            } catch NightAudioError.alreadyRunning {
                throw NightAudioError.alreadyRunning
            } catch {
                $0.night = nil
                throw error
            }
            guard $0.night == nil else { throw NightAudioError.alreadyRunning }
            guard !$0.checkNeeded else { throw NightAudioError.hearingCheckNeeded }
            let noise = min(try Self.checked(noiseLevel), Self.loudestNoise)
            let ceiling = try Self.checked(ceiling)
            guard !$0.microphoneDenied else { throw MicrophoneDenied() }
            $0.night = Night(ceiling: ceiling, noiseLevel: $0.interrupted ? nil : noise)
        }
    }

    /// Plays one cue, clamped to the ceiling. Throws `.notRunning`, `.cuesBlocked` or `.invalidLevel`.
    public func play(signature: SignatureID, level: DBFS) async throws {
        try state.withLock {
            try $0.log.recordThrowing(.play(signature: signature, level: level))
            guard var night = $0.night else { throw NightAudioError.notRunning }
            guard !$0.interrupted, !night.routeChanged else { throw NightAudioError.cuesBlocked }
            let clamped = min(try Self.checked(level), night.ceiling)
            night.sounding = SoundingSound(signature: signature, level: clamped)
            night.cueAge = 0
            $0.night = night
            $0.played.append(PlayedCue(signature: signature, level: clamped))
        }
    }

    /// Lowers the ceiling, and any cue above it. Throws `.notRunning` or `.invalidCeilingReduction`.
    public func lowerCeiling(byDecibels decibels: Double) async throws -> DBFS {
        try state.withLock {
            try $0.log.recordThrowing(.lowerCeiling(byDecibels: decibels))
            guard var night = $0.night else { throw NightAudioError.notRunning }
            guard decibels.isFinite, decibels >= 0 else {
                throw NightAudioError.invalidCeilingReduction
            }
            let lowered = DBFS(value: max(night.ceiling.value - decibels, -160))
            night.ceiling = lowered
            if let level = night.soundingLevel { night.sounding?.level = min(level, lowered) }
            $0.night = night
            return lowered
        }
    }

    /// Stops all cues.
    public func stopCues() async {
        state.withLock {
            $0.log.record(.stopCues)
            $0.night?.sounding = nil
        }
    }

    /// Ends the night and finishes every open stream, even when no night is in progress.
    public func endNight() async {
        state.withLock {
            $0.log.record(.endNight)
            $0.night = nil
            // Safe under the lock: no stream has an `onTermination` handler to call back.
            for stream in $0.eventStreams { stream.finish() }
            for stream in $0.micStreams { stream.finish() }
            $0.eventStreams = []
            $0.micStreams = []
        }
    }

    /// Returns a new stream of the events sent from now until `endNight`.
    public func events() -> AsyncStream<AudioEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: AudioEvent.self)
        state.withLock {
            $0.log.record(.events)
            $0.eventStreams.append(continuation)
        }
        return stream
    }

    /// Returns a new stream of the samples sent from now until `endNight`.
    public func micLevels() -> AsyncStream<MicLevelSample> {
        let (stream, continuation) = AsyncStream.makeStream(of: MicLevelSample.self)
        state.withLock {
            $0.log.record(.micLevels)
            $0.micStreams.append(continuation)
        }
        return stream
    }

    /// Notes that a linked hearing check has begun. Pass the result to `completeHearingCheck`.
    /// Throws `.interrupted` while an interruption is in progress.
    fileprivate func beginHearingCheck() throws -> Int {
        try state.withLock {
            guard !$0.interrupted else { throw HearingCheckError.interrupted }
            return $0.cancellingEvents
        }
    }

    /// Whether no event has cancelled the check since it began.
    fileprivate func isCurrentHearingCheck(_ begun: Int) -> Bool {
        state.withLock { $0.cancellingEvents == begun }
    }

    /// Accepts a heard level, unless an event has cancelled the check since it began. One step under
    /// the lock, so an event can't slip in between and have its refusal cleared.
    fileprivate func completeHearingCheck(_ begun: Int) -> Bool {
        state.withLock {
            guard $0.cancellingEvents == begun else { return false }
            $0.checkNeeded = false
            return true
        }
    }

    /// Refuses NaN, infinite and above 0; counts anything below -160 as -160.
    private static func checked(_ level: DBFS) throws -> DBFS {
        guard level.value.isFinite, level.value <= 0 else { throw NightAudioError.invalidLevel }
        return DBFS(value: max(level.value, -160))
    }
}

/// A ``HearingCheck`` in which the user always hears the sound at the same level.
///
/// Link it to a ``FakeNightAudioEngine`` to share one sound output, as the real ones do: that
/// engine's route changes and interruptions cancel a running check, no check can start during an
/// interruption, and a completed check lets the engine start a night again.
public final class FakeHearingCheck: HearingCheck {
    /// A call the check received.
    public enum Call: Equatable, Sendable {
        /// A call to `begin`.
        case begin(signature: SignatureID, source: SoundSource)
        /// A call to `heard()`.
        case heard
        /// A call to `cancel()`.
        case cancel
    }

    private struct State: Sendable {
        var log = CallLog<Call>()
        /// The signature of the check in progress; nil if there is none.
        var running: SignatureID?
        /// What the linked engine returned when the check began.
        var begun = 0
        var beganAt: ContinuousClock.Instant
    }

    // Locking order: this check may call the engine while holding its own lock, never the reverse.
    private let engine: FakeNightAudioEngine?
    private let levelAfter: @Sendable (Duration) -> DBFS
    /// How many seconds after `begin` the check ends by itself.
    private let lifetime: Double
    private let now: @Sendable () -> ContinuousClock.Instant
    private let state: Locked<State>

    /// Creates a check whose `heard()` returns `levelWhenHeard`, exactly as given, optionally linked
    /// to an engine. It never ends by itself.
    public init(levelWhenHeard: DBFS, engine: FakeNightAudioEngine? = nil) {
        levelAfter = { _ in levelWhenHeard }
        lifetime = .infinity
        self.engine = engine
        now = { .now }
        state = Locked(State(beganAt: .now))
    }

    /// Creates a check that starts at -80 dBFS and rises with time, up to -20 dBFS, optionally linked to
    /// an engine. It ends by itself 5 s after reaching -20. The contract allows at most 5 dB per second.
    ///
    /// - Parameter now: Returns the time, by default the real one. Pass a time that the test sets, so that
    ///   a slow machine can't change the result. It must not use this check.
    public init(
        risingBy decibelsPerSecond: Double, engine: FakeNightAudioEngine? = nil,
        now: @escaping @Sendable () -> ContinuousClock.Instant = { .now }
    ) {
        levelAfter = { DBFS(value: min(-80 + decibelsPerSecond * ($0 / .seconds(1)), -20)) }
        lifetime = decibelsPerSecond > 0 ? 60 / decibelsPerSecond + 5 : .infinity
        self.engine = engine
        self.now = now
        state = Locked(State(beganAt: now()))
    }

    /// Every call so far, oldest first, including failed ones.
    public var calls: [Call] { state.withLock { $0.log.calls } }

    /// Makes the next throwing call throw `error` and do nothing else. Calls to this add up.
    ///
    /// One exception, from the contract: if `begin` throws, no check is in progress afterwards,
    /// including one that was already running.
    public func failNext(with error: any Error) {
        state.withLock { $0.log.failNext(with: error) }
    }

    /// The check's sound; nil if no check is in progress. A check made with `levelWhenHeard` doesn't
    /// fade in: it sounds at that level from the start.
    public var sounding: SoundingSound? {
        state.withLock {
            let age = now() - $0.beganAt
            guard let signature = $0.running, age / .seconds(1) < lifetime,
                engine?.isCurrentHearingCheck($0.begun) ?? true
            else { return nil }
            return SoundingSound(signature: signature, level: levelAfter(age))
        }
    }

    /// Starts a check, or restarts one that is running. Throws `.interrupted` if the linked engine is
    /// in an interruption.
    public func begin(signature: SignatureID, source: SoundSource) async throws {
        try state.withLock {
            $0.running = nil
            try $0.log.recordThrowing(.begin(signature: signature, source: source))
            $0.begun = try engine?.beginHearingCheck() ?? 0
            $0.running = signature
            $0.beganAt = now()
        }
    }

    /// Ends the check and returns the level. Throws `.notRunning` if no check is in progress, also when
    /// it has ended by itself.
    public func heard() async throws -> DBFS {
        try state.withLock {
            try $0.log.recordThrowing(.heard)
            let age = now() - $0.beganAt
            let isRunning = $0.running != nil && age / .seconds(1) < lifetime
            $0.running = nil
            guard isRunning else { throw HearingCheckError.notRunning }
            if let engine, !engine.completeHearingCheck($0.begun) {
                throw HearingCheckError.notRunning
            }
            return levelAfter(age)
        }
    }

    /// Stops the check without a result.
    public func cancel() async {
        state.withLock {
            $0.log.record(.cancel)
            $0.running = nil
        }
    }
}

#endif

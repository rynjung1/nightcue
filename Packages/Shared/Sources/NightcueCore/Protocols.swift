import Foundation

/// Tells the time. Injected, so tests can control it.
public protocol NightcueClock: Sendable {
    /// The current time.
    var now: Date { get }
}

// MARK: Data (implemented by NightcueSessions, ws1)

/// Why a store refused a request.
public enum StoreError: Error, Equatable, Sendable {
    /// No session has that id.
    case notFound
    /// The end time is before the session's start.
    case endBeforeStart
}

/// Stores the user's subjects.
public protocol SubjectStore: Sendable {
    /// Returns every subject, in no promised order.
    func all() async throws -> [Subject]
    /// Saves a subject, replacing any with the same id.
    func save(_ subject: Subject) async throws
    /// Deletes one subject. Does nothing if the id is unknown.
    func delete(_ id: SubjectID) async throws
    /// Deletes every subject.
    func deleteAll() async throws
}

/// Stores study sessions.
public protocol StudySessionStore: Sendable {
    /// Starts a session and returns it. Its `endConfirmed` is false.
    func begin(app: StudyApp, mode: ListeningMode, at time: Date) async throws -> StudySession
    /// Ends a session. `confirmed` becomes its `endConfirmed`: true if the end was observed or the
    /// user gave it, false if it is an estimate. If the session has already ended, replaces its end
    /// time and the flag. Throws `StoreError.notFound` if the session is unknown. Throws
    /// `StoreError.endBeforeStart`, and changes neither, if `time` is before the session's start.
    func finish(_ id: UUID, at time: Date, confirmed: Bool) async throws
    /// Sets a session's subject. `confirmed` is false for a guess. Leaves `endConfirmed` alone.
    /// Throws `StoreError.notFound` if the session is unknown.
    func assign(subject: SubjectID, to session: UUID, confirmed: Bool) async throws
    /// Returns the sessions that start in the range, oldest first. Includes `from`, excludes `to`.
    func sessions(from: Date, to: Date) async throws -> [StudySession]
    /// Deletes every session.
    func deleteAll() async throws
}

/// Stores the record of each night.
public protocol NightLogStore: Sendable {
    /// Saves a night, replacing any with the same `plan.night`.
    func save(_ summary: NightSummary) async throws
    /// Returns the latest `count` nights, oldest first. Returns nothing if `count` is 0 or less.
    func nights(last count: Int) async throws -> [NightSummary]
    /// Deletes every night.
    func deleteAll() async throws
}

/// Stores self-check scores.
public protocol SelfCheckStore: Sendable {
    /// Saves a score. Saving the same subject and date again replaces the score.
    func save(_ score: SelfCheckScore) async throws
    /// Returns the scores dated in the range, oldest first. Includes `from`, excludes `to`.
    func scores(from: Date, to: Date) async throws -> [SelfCheckScore]
    /// Deletes every score.
    func deleteAll() async throws
}

// MARK: Audio (implemented by NightcueAudio, ws2)

/// Plays a subject's signature while the user studies.
///
/// When the output moves from headphones to other headphones, the loop may go on, or start again
/// within 2 s. It is silent in between, `isPlaying` is false while it is, and nothing is heard from
/// the phone's speaker. If no headphones are there by then, or after a call, an interruption or a
/// services reset, it stays silent for good. `stop()`, a new `start`, a hearing check or a night
/// that begins while it waits ends the wait for good; a new `start` then plays its own loop. It
/// comes back at no more than the level it had, and fades in.
public protocol StudySoundPlayer: Sendable {
    /// Starts looping a signature, in place of any that is already looping. The study sound plays
    /// only through headphones: without them this throws, and nothing can be heard. It may first
    /// wait a short, limited time for headphones to connect, in silence. A Bluetooth speaker can
    /// look the same to iOS as Bluetooth headphones, so refusing one is not promised. If this
    /// throws, nothing is playing, including a loop that was playing before.
    func start(signature: SignatureID, mode: ListeningMode) async throws
    /// Stops the loop.
    func stop() async
    /// Whether a loop started by `start` is being played now. False before the first start, while a
    /// start is still going or one loop replaces another, after `stop()`, after a `start` that
    /// threw, and as soon as the loop has stopped by itself: earbuds out, a call, another app
    /// interrupting ours, the audio system starting again, or the engine stopping without notice.
    /// Music that plays alongside leaves it true. Asking never starts or stops anything.
    ///
    /// When in doubt, false. True is not proof that the user hears the sound until two cases have
    /// been measured on the iPhone: AirPods that the iPad takes over, and a start during a call.
    /// Until then, don't count a session's end as observed because of this alone.
    var isPlaying: Bool { get async }
}

/// Plays the night's pink noise and cues, and measures microphone levels.
public protocol NightAudioEngine: Sendable {
    /// Starts pink noise and the mic tap. `ceiling` is enforced for every cue. During a night it
    /// throws `.alreadyRunning`, even if a level is also bad, and changes nothing about that night:
    /// its cue, ceiling, blocked state and streams. Otherwise, if the output device has changed
    /// since the last completed hearing check, during a night or not, it throws
    /// `.hearingCheckNeeded` until `heard()` returns a level again; starting or cancelling a check
    /// doesn't count. Otherwise, if `ceiling` or `noiseLevel` is NaN, infinite or above 0, it
    /// throws `.invalidLevel` and does not start. A finite level below -160 counts as -160. If it
    /// throws, open streams stay open, and unless the error is `.alreadyRunning`, no night is in
    /// progress. `ceiling` always comes from a new hearing check.
    func beginNight(source: SoundSource, noiseLevel: DBFS, ceiling: DBFS) async throws
    /// Plays one cue, clamped to the ceiling. Throws, and plays nothing, for the first of these
    /// that applies: `.notRunning` if no night is in progress; `.cuesBlocked` after an interruption
    /// begins, until it ends, or after a route change, for the rest of the night; `.invalidLevel`
    /// if `level` is NaN, infinite or above 0. A finite level below -160 counts as -160. Replaces a
    /// cue that is still sounding, so two never sound together.
    func play(signature: SignatureID, level: DBFS) async throws
    /// Lowers tonight's ceiling and returns the new one. Applies within 50 ms, including to a cue
    /// that is already sounding. Throws `.notRunning` if no night is in progress, even if
    /// `decibels` is also bad. Otherwise throws `.invalidCeilingReduction`, leaving the ceiling
    /// unchanged, if `decibels` is negative or not finite. Still works while cues are blocked.
    /// Stops at -160. Only the next night's `beginNight`, with a new hearing check, can set a
    /// higher ceiling.
    func lowerCeiling(byDecibels decibels: Double) async throws -> DBFS
    /// Stops all cues. A stopped cue never resumes; only a new `play` makes sound.
    func stopCues() async
    /// Ends the night and finishes every open stream from `events()` and `micLevels()`, even when
    /// no night is in progress.
    func endNight() async
    /// Route changes and interruptions. The engine stops cues before it reports `.routeChanged` or
    /// `.interruptionBegan`, and a stopped cue never resumes. Before it reports `.routeChanged` it
    /// also stops the pink noise, whose level was set for the old output, and the noise stays off
    /// until the next `beginNight`. The night goes on, and microphone levels still arrive. A route
    /// notification without a change of output device has no effect and is not reported. Each call
    /// returns its own stream, carrying values from that moment on. May be called before
    /// `beginNight`. Finishes at `endNight`.
    func events() -> AsyncStream<AudioEvent>
    /// Microphone levels, always finite and in -160...0. Each call returns its own stream, carrying
    /// values from that moment on. May be called before `beginNight`. Finishes at `endNight`.
    func micLevels() -> AsyncStream<MicLevelSample>
}

/// Finds the quietest level the user can hear tonight, which becomes the night's ceiling.
public protocol HearingCheck: Sendable {
    /// Starts a slow fade-in of the signature from silence: it starts at -80 dBFS or below, where
    /// the level may change freely, reaches -80 within 1 s of this call returning, and keeps rising
    /// from there by at most 5 dB per second, without jumps larger than 0.5 dB. It never goes above
    /// -20 dBFS. If nobody answers, it ends by itself within 10 s of reaching -20, as after
    /// `cancel()`. While a check is running, restarts from -80 dBFS or below with the new signature.
    /// If it throws, no check is in progress, including one that was already running. Throws
    /// `.interrupted` while an interruption is in progress. A change of output device, or an
    /// interruption, cancels a running check; a route notification without a change does not. The
    /// sound stops whenever the check ends, and never resumes.
    func begin(signature: SignatureID, source: SoundSource) async throws
    /// User tapped "I hear it": stops the sound and returns the level that was sounding at that
    /// moment, as `play` means levels, finite and in -160...0. Throws `.notRunning` if no check is
    /// in progress, including after `cancel()`, a second tap, a change of output device or an
    /// interruption, and after the check has ended by itself.
    func heard() async throws -> DBFS
    /// Stops the check and its sound, without a result.
    func cancel() async
}

// MARK: Sensing (implemented by NightcueSensing, ws3)

/// Turns microphone levels into sleep estimates.
public protocol SleepSignalSource: Sendable {
    /// Returns estimates for the night that began at `lightsOut`, fed by `mic`.
    func estimates(mic: AsyncStream<MicLevelSample>, lightsOut: Date) -> AsyncStream<SleepEstimate>
}

/// Reads sleep stages recorded by a sleep tracker.
public protocol SleepHistoryProvider: Sendable {
    /// Returns the stages that overlap the range (`end > from && start < to`), uncut and oldest
    /// first. Empty if no tracker wrote any.
    func stages(from: Date, to: Date) async throws -> [SleepStageInterval]
}

// MARK: Policy (implemented by NightcuePolicy, ws4) — pure, Foundation only

/// Decides what tonight should play.
public protocol NightPlanning: Sendable {
    /// Returns tonight's plan. Same inputs, same plan.
    func plan(
        night: Date, sessions: [StudySession], subjects: [Subject],
        history: [NightSummary], ceiling: DBFS
    ) -> NightPlan
}

/// Decides, moment by moment, when to cue and when to stop. Same inputs, same actions.
///
/// A returned array with `.stopCues` never contains `.play`.
public protocol CueControlling: Sendable {
    /// Takes a new sleep estimate and returns what to do now.
    mutating func handle(_ estimate: SleepEstimate) -> [CueAction]
    /// Takes an audio event and returns what to do now.
    mutating func handle(_ event: AudioEvent) -> [CueAction]
}

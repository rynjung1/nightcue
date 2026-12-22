import Foundation

/// Tells the time. Injected, so tests can control it.
public protocol NightcueClock: Sendable {
    /// The current time.
    var now: Date { get }
}

// MARK: Data (implemented by NightcueSessions, ws1)

/// Stores the user's subjects.
public protocol SubjectStore: Sendable {
    /// Returns every subject.
    func all() async throws -> [Subject]
    /// Saves a subject.
    func save(_ subject: Subject) async throws
    /// Deletes one subject.
    func delete(_ id: SubjectID) async throws
    /// Deletes every subject.
    func deleteAll() async throws
}

/// Stores study sessions.
public protocol StudySessionStore: Sendable {
    /// Starts a session and returns it.
    func begin(app: StudyApp, mode: ListeningMode, at time: Date) async throws -> StudySession
    /// Ends a session.
    func finish(_ id: UUID, at time: Date) async throws
    /// Sets a session's subject. `confirmed` is false for a guess.
    func assign(subject: SubjectID, to session: UUID, confirmed: Bool) async throws
    /// Returns the sessions in a time range.
    func sessions(from: Date, to: Date) async throws -> [StudySession]
    /// Deletes every session.
    func deleteAll() async throws
}

/// Stores the record of each night.
public protocol NightLogStore: Sendable {
    /// Saves a night.
    func save(_ summary: NightSummary) async throws
    /// Returns the latest nights, at most `count`.
    func nights(last count: Int) async throws -> [NightSummary]
    /// Deletes every night.
    func deleteAll() async throws
}

/// Stores self-check scores.
public protocol SelfCheckStore: Sendable {
    /// Saves a score. Saving the same subject and date again replaces the score.
    func save(_ score: SelfCheckScore) async throws
    /// Returns the scores in a time range.
    func scores(from: Date, to: Date) async throws -> [SelfCheckScore]
    /// Deletes every score.
    func deleteAll() async throws
}

// MARK: Audio (implemented by NightcueAudio, ws2)

/// Plays a subject's signature while the user studies.
public protocol StudySoundPlayer: Sendable {
    /// Starts looping a signature.
    func start(signature: SignatureID, mode: ListeningMode) async throws
    /// Stops the loop.
    func stop() async
}

/// Plays the night's pink noise and cues, and measures microphone levels.
public protocol NightAudioEngine: Sendable {
    /// Starts pink noise and the mic tap. `ceiling` is enforced for every cue.
    func beginNight(source: SoundSource, noiseLevel: DBFS, ceiling: DBFS) async throws
    /// Plays one cue, clamped to the ceiling.
    func play(signature: SignatureID, level: DBFS) async throws
    /// Lowers tonight's ceiling and returns the new one. Applies at once, including to a cue that
    /// is already sounding. Throws, leaving the ceiling unchanged, if `decibels` is negative or not
    /// finite. Only the next `beginNight`, with a new hearing check, can set a higher ceiling.
    func lowerCeiling(byDecibels decibels: Double) async throws -> DBFS
    /// Stops all cues.
    func stopCues() async
    /// Ends the night.
    func endNight() async
    /// Route changes and interruptions, as they happen.
    func events() -> AsyncStream<AudioEvent>
    /// Microphone levels, one per 100 ms window.
    func micLevels() -> AsyncStream<MicLevelSample>
}

/// Finds the quietest level the user can hear tonight, which becomes the night's ceiling.
public protocol HearingCheck: Sendable {
    /// Starts a slow fade-in of the signature from silence.
    func begin(signature: SignatureID, source: SoundSource) async throws
    /// User tapped "I hear it": stops and returns the level at that moment.
    func heard() async -> DBFS
    /// Stops the check without a result.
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
    /// Returns the stages in a time range; empty if no tracker wrote any.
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
public protocol CueControlling: Sendable {
    /// Takes a new sleep estimate and returns what to do now.
    mutating func handle(_ estimate: SleepEstimate) -> [CueAction]
    /// Takes an audio event and returns what to do now.
    mutating func handle(_ event: AudioEvent) -> [CueAction]
}

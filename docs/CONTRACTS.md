# NightcueCore contracts (v0)

These are the only types modules share. WS0 turns this file into compiling code in
`Packages/Shared/Sources/NightcueCore`, adds public memberwise initializers, doc comments,
and a fake for every protocol in NightcueTestSupport. After the `v0-contracts` tag, the code
is the source of truth and this file must match it; changes need a Contract Change Request.

Conventions: everything is `Sendable`; value types are `Codable` so nights can be logged and
replayed; times are `Date`; durations are `TimeInterval` seconds; loudness is dBFS (≤ 0).

## Types

```swift
import Foundation

public typealias SubjectID = UUID

public struct SignatureID: RawRepresentable, Hashable, Codable, Sendable {
    public var rawValue: String            // e.g. "sig-03"
    public init(rawValue: String) { self.rawValue = rawValue }
}

public enum StudyApp: String, Codable, Sendable, CaseIterable {
    case goodNotes, googleDocs, quizlet, paper, inAppFlashcards
}

public enum ListeningMode: String, Codable, Sendable {
    case overMusic                         // Spotify or Apple Music keeps playing; signature mixes on top
    case alone                             // noise-cancelling headphones, no music
}

public struct WeeklySlot: Hashable, Codable, Sendable {
    public var weekday: Int                // 1 = Sunday ... 7 = Saturday (Calendar convention)
    public var startMinute: Int            // minutes after local midnight
    public var endMinute: Int
}

public struct Subject: Identifiable, Hashable, Codable, Sendable {
    public var id: SubjectID
    public var name: String                // "MATH 239"
    public var signatureID: SignatureID
    public var studyApps: Set<StudyApp>
    public var schedule: [WeeklySlot]      // optional; used to guess the subject
}

public struct StudySession: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var app: StudyApp
    public var subjectID: SubjectID?       // nil until guessed or confirmed
    public var subjectConfirmed: Bool
    public var mode: ListeningMode
    public var start: Date
    public var end: Date?                  // nil while running
}

public struct DBFS: Hashable, Comparable, Codable, Sendable {
    public var value: Double               // ≤ 0; 0 is full scale
    public static func < (a: DBFS, b: DBFS) -> Bool { a.value < b.value }
}

public enum SoundSource: Hashable, Codable, Sendable {
    case earbuds
    case speaker(distanceMeters: Double)
}

public struct SubjectWeight: Hashable, Codable, Sendable {
    public var subjectID: SubjectID
    public var signatureID: SignatureID
    public var weight: Double              // share of tonight's cues; weights sum to 1
}

public struct NightPlan: Codable, Sendable {
    public var night: Date                 // start of the local evening this night belongs to
    public var cued: [SubjectWeight]       // empty on an adaptation night
    public var uncuedControl: SubjectID?   // studied today, deliberately not cued
    public var isAdaptationNight: Bool     // plays a meaningless control sound only
    public var controlSignature: SignatureID // used on adaptation nights
    public var cueWindow: ClosedRange<TimeInterval> // seconds after sleep onset; default 900...10_800
    public var cueInterval: TimeInterval   // default 10
    public var maxCueTime: TimeInterval    // default 1_800 (30 min of cueing); cue time = cues × cueInterval
    public var ceiling: DBFS               // from tonight's hearing check; never exceeded
}

public struct MicLevelSample: Codable, Sendable {
    public var time: Date
    public var rms: DBFS                   // 100 ms window
    public var cuePlaying: Bool            // a cue overlapped this window; ignore it for stirring
}

public struct SleepEstimate: Codable, Sendable {
    public var time: Date
    public var sleepOnset: Date?           // nil until detected
    public var pDeep: Double               // 0...1, rough probability of deep (N3) sleep
    public var stirring: Bool              // movement or noise just detected
    public var signalOK: Bool              // false if the input stream stalled
}

public enum AudioEvent: Sendable, Equatable {
    case routeChanged                      // earbuds unplugged, Bluetooth dropped, speaker change
    case interruptionBegan                 // alarm, call, Siri
    case interruptionEnded
}

public enum NightAudioError: Error, Equatable, Sendable {
    case notRunning                        // no night in progress
    case invalidCeilingReduction           // negative, NaN or infinite: would raise or corrupt it
}

public enum StopReason: String, Codable, Sendable {
    case stirring, signalLost, windowEnded, capReached, routeChanged, interrupted, userEnded
}

public enum CueAction: Sendable, Equatable {
    case play(SignatureID, level: DBFS)
    case lowerCeiling(byDecibels: Double)
    case stopCues(StopReason)
}

public struct CueEvent: Codable, Sendable {
    public var time: Date
    public var signatureID: SignatureID
    public var level: DBFS
    public var pDeep: Double
}

public enum SleepStage: String, Codable, Sendable { case awake, rem, core, deep, unknown }

public struct SleepStageInterval: Codable, Sendable {
    public var start: Date
    public var end: Date
    public var stage: SleepStage
}

public struct NightSummary: Codable, Sendable {
    public var plan: NightPlan
    public var lightsOut: Date
    public var sleepOnset: Date?
    public var cues: [CueEvent]
    public var stops: [StopReason]
    public var healthStages: [SleepStageInterval]   // empty if no tracker wrote stages
}

public struct SelfCheckScore: Hashable, Codable, Sendable {
    public var subjectID: SubjectID
    public var date: Date
    public var score: Double               // 0...1, share of practice problems correct
}
```

## Protocols

```swift
public protocol NightcueClock: Sendable {
    var now: Date { get }
}

// MARK: Data (implemented by NightcueSessions, ws1)
public protocol SubjectStore: Sendable {
    func all() async throws -> [Subject]
    func save(_ subject: Subject) async throws
    func delete(_ id: SubjectID) async throws
    func deleteAll() async throws
}

public protocol StudySessionStore: Sendable {
    func begin(app: StudyApp, mode: ListeningMode, at time: Date) async throws -> StudySession
    func finish(_ id: UUID, at time: Date) async throws
    func assign(subject: SubjectID, to session: UUID, confirmed: Bool) async throws
    func sessions(from: Date, to: Date) async throws -> [StudySession]
    func deleteAll() async throws
}

public protocol NightLogStore: Sendable {
    func save(_ summary: NightSummary) async throws
    func nights(last count: Int) async throws -> [NightSummary]
    func deleteAll() async throws
}

public protocol SelfCheckStore: Sendable {
    /// Saving the same subject and date again replaces the score.
    func save(_ score: SelfCheckScore) async throws
    func scores(from: Date, to: Date) async throws -> [SelfCheckScore]
    func deleteAll() async throws
}

// MARK: Audio (implemented by NightcueAudio, ws2)
public protocol StudySoundPlayer: Sendable {
    func start(signature: SignatureID, mode: ListeningMode) async throws
    func stop() async
}

public protocol NightAudioEngine: Sendable {
    /// Starts pink noise and the mic tap. `ceiling` is enforced for every cue.
    func beginNight(source: SoundSource, noiseLevel: DBFS, ceiling: DBFS) async throws
    /// Plays one cue, clamped to the ceiling.
    func play(signature: SignatureID, level: DBFS) async throws
    /// Lowers tonight's ceiling and returns the new one. Applies at once, including to a cue that
    /// is already sounding. Throws, leaving the ceiling unchanged, if `decibels` is negative or not
    /// finite. Only the next `beginNight`, with a new hearing check, can set a higher ceiling.
    func lowerCeiling(byDecibels decibels: Double) async throws -> DBFS
    func stopCues() async
    func endNight() async
    func events() -> AsyncStream<AudioEvent>
    func micLevels() -> AsyncStream<MicLevelSample>
}

public protocol HearingCheck: Sendable {
    /// Starts a slow fade-in of the signature from silence.
    func begin(signature: SignatureID, source: SoundSource) async throws
    /// User tapped "I hear it": stops and returns the level at that moment.
    func heard() async -> DBFS
    func cancel() async
}

// MARK: Sensing (implemented by NightcueSensing, ws3)
public protocol SleepSignalSource: Sendable {
    func estimates(mic: AsyncStream<MicLevelSample>, lightsOut: Date) -> AsyncStream<SleepEstimate>
}

public protocol SleepHistoryProvider: Sendable {
    func stages(from: Date, to: Date) async throws -> [SleepStageInterval]
}

// MARK: Policy (implemented by NightcuePolicy, ws4) — pure, Foundation only
public protocol NightPlanning: Sendable {
    func plan(night: Date, sessions: [StudySession], subjects: [Subject],
              history: [NightSummary], ceiling: DBFS) -> NightPlan
}

public protocol CueControlling: Sendable {
    mutating func handle(_ estimate: SleepEstimate) -> [CueAction]
    mutating func handle(_ event: AudioEvent) -> [CueAction]
}
```

## Invariants every implementation and fake must respect
1. A `.play` level is at most the current ceiling: `plan.ceiling` minus every `.lowerCeiling`
   emitted so far tonight. NightAudioEngine lowers its own ceiling to match, clamps again, and
   never raises it during a night.
2. No `.play` outside `plan.cueWindow` (measured from `sleepOnset`) or before onset is known.
3. Cues per night × `plan.cueInterval` ≤ `plan.maxCueTime` (defaults: 180 cues); gap between cue
   starts ≥ `plan.cueInterval`. Control cues on an adaptation night count too.
4. `stirring == true`, `signalOK == false`, `.routeChanged` or `.interruptionBegan` produce
   `.stopCues` in the same call.
5. Only signatures of subjects studied that day (or the control signature on an adaptation night)
   are ever played.
6. Same inputs, same outputs: Policy uses no randomness, no system clock, no I/O.

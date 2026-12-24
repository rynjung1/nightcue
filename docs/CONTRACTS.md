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
    public var endConfirmed: Bool          // false while running and when the end is our estimate; true
                                           // when it was observed or the user gave it. A session
                                           // counts for a plan or a report only with an `end` and
                                           // with this true. Last in the initializer, default false.
}

public struct DBFS: Hashable, Comparable, Codable, Sendable {
    public var value: Double               // Finite and in -160...0. 0 is full scale;
                                           // digital silence is -160. Not validated here.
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
    public var ceiling: DBFS               // from tonight's hearing check; never exceeded. The
                                           // night's starting ceiling; `lowerCeiling` can only
                                           // reduce it.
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

public enum AudioEvent: Codable, Sendable, Equatable {
    case routeChanged                      // earbuds unplugged, Bluetooth dropped, speaker change. Only a
                                           // real change of output device, not every notification
    case interruptionBegan                 // alarm, call, Siri
    case interruptionEnded
}

public enum NightAudioError: Error, Equatable, Sendable {
    case notRunning                        // no night in progress
    case invalidCeilingReduction           // negative, NaN or infinite: would raise or corrupt it
    case alreadyRunning                    // beginNight during a night
    case invalidLevel                      // NaN, infinite or above 0
    case cuesBlocked                       // interrupted, or route changed
    case hearingCheckNeeded                // output changed since the check
}

public enum HearingCheckError: Error, Equatable, Sendable {
    case notRunning                        // no check in progress
    case interrupted                       // a call or alarm has the audio
}

public enum StoreError: Error, Equatable, Sendable {
    case notFound                          // no session with that id
    case endBeforeStart                    // end time is before the start
}

public enum StopReason: String, Codable, Sendable {
    case stirring, signalLost, windowEnded, capReached, routeChanged, interrupted, userEnded
}

public enum CueAction: Codable, Sendable, Equatable {
    case play(SignatureID, level: DBFS)
    case lowerCeiling(byDecibels: Double)  // always finite and at least 0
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
    public var date: Date                  // start of the local day of the self-check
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
    /// Returns every subject, in no promised order.
    func all() async throws -> [Subject]
    /// Saves a subject, replacing any with the same id.
    func save(_ subject: Subject) async throws
    /// Deletes one subject. Does nothing if the id is unknown.
    func delete(_ id: SubjectID) async throws
    func deleteAll() async throws
}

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
    func deleteAll() async throws
}

public protocol NightLogStore: Sendable {
    /// Saves a night, replacing any with the same `plan.night`.
    func save(_ summary: NightSummary) async throws
    /// Returns the latest `count` nights, oldest first. Returns nothing if `count` is 0 or less.
    func nights(last count: Int) async throws -> [NightSummary]
    func deleteAll() async throws
}

public protocol SelfCheckStore: Sendable {
    /// Saving the same subject and date again replaces the score.
    func save(_ score: SelfCheckScore) async throws
    /// Returns the scores dated in the range, oldest first. Includes `from`, excludes `to`.
    func scores(from: Date, to: Date) async throws -> [SelfCheckScore]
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
public protocol SleepSignalSource: Sendable {
    func estimates(mic: AsyncStream<MicLevelSample>, lightsOut: Date) -> AsyncStream<SleepEstimate>
}

public protocol SleepHistoryProvider: Sendable {
    /// Returns the stages that overlap the range (`end > from && start < to`), uncut and oldest
    /// first. Empty if no tracker wrote any.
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
   emitted so far tonight, but not below -160. NightAudioEngine lowers its own ceiling to match,
   clamps again, and never raises it during a night. `beginNight` cannot restart a night to get
   around this: while one is in progress it throws `.alreadyRunning` and changes nothing.
2. No `.play` outside `plan.cueWindow` (measured from `sleepOnset`) or before onset is known.
3. Cues per night × `plan.cueInterval` ≤ `plan.maxCueTime` (defaults: 180 cues); gap between cue
   starts ≥ `plan.cueInterval`. Control cues on an adaptation night count too.
4. `stirring == true`, `signalOK == false`, `.routeChanged` or `.interruptionBegan` produce
   `.stopCues` in the same call. A returned array with `.stopCues` never contains `.play`, and
   `.lowerCeiling` is always finite and at least 0.
5. Only signatures of subjects studied that day (or the control signature on an adaptation night)
   are ever played.
6. Same inputs, same outputs: Policy uses no randomness, no system clock, no I/O.
7. Every level is finite and in -160...0; digital silence is -160. `DBFS` does not check this, so
   the boundaries do: `beginNight` and `play` throw `.invalidLevel` for NaN, infinite or above 0 and
   start or play nothing, count a finite level below -160 as -160, and `lowerCeiling` stops at -160.
   State is checked before values: `.alreadyRunning`, `.notRunning`, `.cuesBlocked` and
   `.hearingCheckNeeded` win over errors about a bad number. A valid cue level above the ceiling is
   clamped, not rejected. Levels from `micLevels()`, `heard()` and `.play` always obey the rule.
8. Stopped means stopped, and sounds of one kind never overlap. A new cue replaces the sounding cue,
   a new study loop the old loop, and a new hearing check the old check's sound. A sound that was
   stopped, by a call, an interruption or a route change, never resumes by itself. A stop may fade out,
   but the sound must be silent within 50 ms.
   One exception, for the study loop only: when the output moves from headphones to other headphones,
   it may go on, or start again within 2 s. It is silent in between, `isPlaying` is false while it is,
   and nothing is heard from the phone's speaker. If no headphones are there by then, or after a call,
   an interruption or a services reset, it stays silent for good. `stop()`, a new `start`, a hearing
   check or a night that begins while it waits ends the wait for good; a new `start` then plays its own
   loop. It comes back at no more than the level it had, and fades in. Cues, the pink noise and the
   hearing check have no exception.

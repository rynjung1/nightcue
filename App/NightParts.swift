import Foundation
import NightcueCore

/// What a night needs beside the stored data: the sound, the sensing, the decisions and the time. The app gives the
/// real ones, and tests give fakes.
struct NightParts: Sendable {
    /// Plays the night.
    var engine: any NightAudioEngine
    /// The real hearing check. Everyone else uses the coordinator's.
    var hearingCheck: any HearingCheck
    /// The real player. Everyone else uses the coordinator's `studySound`.
    var studySound: any StudySoundPlayer
    /// Whether the app may use the microphone now. It must not ask the user.
    var microphoneIsAllowed: @Sendable () -> Bool
    var planner: any NightPlanning
    /// The user's setting for the cue time of a night, in seconds. It must not ask `AppData` for anything: a deletion
    /// waits for the night, which waits for this.
    var maxCueTime: @Sendable () async -> TimeInterval
    var sleepSignal: any SleepSignalSource
    /// Makes the controller of one night.
    var makeController: @Sendable (NightPlan) -> any CueControlling
    /// The clock on the wall, which can be set.
    var clock: any NightcueClock
    /// A clock that nobody can set, and that goes on while the phone sleeps. The `TrackerAccess` of the same data needs
    /// the same one. No default, so that nobody forgets it.
    var uptime: @Sendable () -> ContinuousClock.Instant
    /// Asks iOS for time to save the end of a night, and returns what gives it back.
    var extraTime: (@Sendable () -> @Sendable () -> Void)?
}

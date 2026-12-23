import Foundation

/// A loudness in dBFS (decibels relative to full scale).
public struct DBFS: Hashable, Comparable, Codable, Sendable {
    /// Finite and in -160...0. 0 is full scale; digital silence is -160. Not validated here.
    public var value: Double

    /// Creates a level. The value is stored as given, without validation.
    public init(value: Double) {
        self.value = value
    }

    /// Whether `a` is quieter than `b`.
    public static func < (a: DBFS, b: DBFS) -> Bool { a.value < b.value }
}

/// Where the night sound comes from.
public enum SoundSource: Hashable, Codable, Sendable {
    /// Earbuds worn in bed.
    case earbuds
    /// A speaker, at a distance from the sleeper in meters.
    case speaker(distanceMeters: Double)
}

/// One loudness reading from the microphone. Holds a level only, never audio.
public struct MicLevelSample: Codable, Sendable {
    /// When the reading was taken.
    public var time: Date
    /// The RMS level over a 100 ms window.
    public var rms: DBFS
    /// Whether a cue overlapped this window; if so, ignore it for stirring.
    public var cuePlaying: Bool

    /// Creates a sample from its parts.
    public init(time: Date, rms: DBFS, cuePlaying: Bool) {
        self.time = time
        self.rms = rms
        self.cuePlaying = cuePlaying
    }
}

/// Something that happened to the audio system during the night.
public enum AudioEvent: Codable, Sendable, Equatable {
    /// Earbuds unplugged, Bluetooth dropped, or the speaker changed.
    /// Only a real change of output device counts, not every route notification.
    case routeChanged
    /// An alarm, a call or Siri took over the audio.
    case interruptionBegan
    /// The interruption is over.
    case interruptionEnded
}

/// Why a ``NightAudioEngine`` refused a request.
public enum NightAudioError: Error, Equatable, Sendable {
    /// No night is in progress.
    case notRunning
    /// The reduction was negative, NaN or infinite, which would raise or corrupt the ceiling.
    case invalidCeilingReduction
    /// `beginNight` was called during a night.
    case alreadyRunning
    /// A level was NaN, infinite or above 0.
    case invalidLevel
    /// Cues are blocked: the audio is interrupted, or the route has changed tonight.
    case cuesBlocked
    /// The output device has changed since the last completed hearing check.
    case hearingCheckNeeded
}

/// Why a ``HearingCheck`` refused a request.
public enum HearingCheckError: Error, Equatable, Sendable {
    /// No check is in progress.
    case notRunning
    /// An interruption is in progress: a call or an alarm has the audio.
    case interrupted
}

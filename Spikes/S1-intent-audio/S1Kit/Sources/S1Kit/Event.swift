import Foundation

/// Who asked for a start or a stop.
public enum Requester: String, Codable, Sendable {
    case appIntent, packageIntent, button
}

public enum AppState: String, Codable, Sendable {
    case active, inactive, background
}

public enum StopCause: String, Codable, Sendable {
    case stopIntent, button, outputUnplugged, interruption, mediaServicesReset, restart
    /// Our own limit, not iOS: see `LoopPlayer.limit`.
    case timeLimit
    /// The player gave up without telling us.
    case playerStopped
}

public enum Step: String, Codable, Sendable {
    case makeSound, setCategory, activate, play, deactivate
}

/// Everything the spike records. No names of devices, apps, music or subjects.
public enum Event: Codable, Equatable, Sendable {
    case trialStarted
    /// Without the app state: at this moment it reads "background" even when the app opens in front.
    /// `screenConnected` and the first beat tell the two apart.
    case launched
    /// iOS made a scene. Absent when an intent launches the app without one.
    case screenConnected
    case startRequested(Requester)
    case stopRequested(Requester)
    /// The loop's position moved, this many seconds after the request.
    case soundStarted(after: Double)
    case alreadyPlaying
    case failed(Step, code: Int)
    case soundStopped(StopCause)
    /// Raw value of `AVAudioSession.RouteChangeReason`.
    case routeChanged(reason: UInt)
    /// Raw value of `AVAudioSession.InterruptionReason`.
    case interruptionBegan(reason: UInt)
    case interruptionEnded
    case protectedDataClosing
    case protectedDataOpened
    case beat(Beat)
}

/// What is true once a second while the process runs.
public struct Beat: Codable, Equatable, Sendable {
    public var state: AppState
    public var protectedDataAvailable: Bool
    /// The loop's position moved since the beat before.
    public var loopRuns: Bool

    public init(state: AppState, protectedDataAvailable: Bool, loopRuns: Bool) {
        self.state = state
        self.protectedDataAvailable = protectedDataAvailable
        self.loopRuns = loopRuns
    }
}

public struct Entry: Codable, Equatable, Sendable {
    public var time: Date
    public var event: Event

    public init(time: Date, event: Event) {
        self.time = time
        self.event = event
    }
}

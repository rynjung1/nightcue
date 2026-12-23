import Foundation

/// A moment-by-moment guess at how the user is sleeping.
public struct SleepEstimate: Codable, Sendable {
    /// When the estimate was made.
    public var time: Date
    /// When the user fell asleep; nil until detected.
    public var sleepOnset: Date?
    /// 0...1, rough probability of deep (N3) sleep.
    public var pDeep: Double
    /// Whether movement or noise was just detected.
    public var stirring: Bool
    /// False if the input stream stalled.
    public var signalOK: Bool

    /// Creates an estimate from its parts.
    public init(time: Date, sleepOnset: Date?, pDeep: Double, stirring: Bool, signalOK: Bool) {
        self.time = time
        self.sleepOnset = sleepOnset
        self.pDeep = pDeep
        self.stirring = stirring
        self.signalOK = signalOK
    }
}

/// A sleep stage, as recorded by a sleep tracker.
public enum SleepStage: String, Codable, Sendable { case awake, rem, core, deep, unknown }

/// A stretch of time spent in one sleep stage.
public struct SleepStageInterval: Codable, Sendable {
    /// When the stage began.
    public var start: Date
    /// When the stage ended.
    public var end: Date
    /// The stage.
    public var stage: SleepStage

    /// Creates an interval from its parts.
    public init(start: Date, end: Date, stage: SleepStage) {
        self.start = start
        self.end = end
        self.stage = stage
    }
}

import Foundation

/// How large a share of tonight's cues one subject gets.
public struct SubjectWeight: Hashable, Codable, Sendable {
    /// The subject to cue.
    public var subjectID: SubjectID
    /// The subject's signature sound.
    public var signatureID: SignatureID
    /// Share of tonight's cues; the weights in a plan sum to 1.
    public var weight: Double

    /// Creates a weight from its parts.
    public init(subjectID: SubjectID, signatureID: SignatureID, weight: Double) {
        self.subjectID = subjectID
        self.signatureID = signatureID
        self.weight = weight
    }
}

/// What to play tonight, when, and how loud at most.
public struct NightPlan: Codable, Sendable {
    /// Start of the local evening this night belongs to.
    public var night: Date
    /// The subjects to cue; empty on an adaptation night.
    public var cued: [SubjectWeight]
    /// A subject studied today and deliberately not cued, if any.
    public var uncuedControl: SubjectID?
    /// Whether tonight plays a meaningless control sound only.
    public var isAdaptationNight: Bool
    /// The control sound used on adaptation nights.
    public var controlSignature: SignatureID
    /// When cues are allowed, in seconds after sleep onset. Default 900...10_800.
    public var cueWindow: ClosedRange<TimeInterval>
    /// The shortest gap between cue starts, in seconds. Default 10.
    public var cueInterval: TimeInterval
    /// The most cue time per night, in seconds. Default 1_800 (30 min of cueing).
    /// Cue time = cues × ``cueInterval``.
    public var maxCueTime: TimeInterval
    /// The loudest a cue may be, from tonight's hearing check; never exceeded. The night's starting
    /// ceiling; `lowerCeiling` can only reduce it.
    public var ceiling: DBFS

    /// Creates a plan from its parts.
    public init(
        night: Date, cued: [SubjectWeight], uncuedControl: SubjectID?, isAdaptationNight: Bool,
        controlSignature: SignatureID, cueWindow: ClosedRange<TimeInterval>,
        cueInterval: TimeInterval, maxCueTime: TimeInterval, ceiling: DBFS
    ) {
        self.night = night
        self.cued = cued
        self.uncuedControl = uncuedControl
        self.isAdaptationNight = isAdaptationNight
        self.controlSignature = controlSignature
        self.cueWindow = cueWindow
        self.cueInterval = cueInterval
        self.maxCueTime = maxCueTime
        self.ceiling = ceiling
    }
}

/// Why cues stopped.
public enum StopReason: String, Codable, Sendable {
    case stirring, signalLost, windowEnded, capReached, routeChanged, interrupted, userEnded
}

/// Something a ``CueControlling`` wants the audio engine to do.
public enum CueAction: Codable, Sendable, Equatable {
    /// Play one cue at a level.
    case play(SignatureID, level: DBFS)
    /// Lower tonight's ceiling by this many decibels. Always finite and at least 0.
    case lowerCeiling(byDecibels: Double)
    /// Stop cues, for this reason.
    case stopCues(StopReason)
}

/// A cue that was played, for the night's log.
public struct CueEvent: Codable, Sendable {
    /// When the cue played.
    public var time: Date
    /// The sound played.
    public var signatureID: SignatureID
    /// The level it was played at.
    public var level: DBFS
    /// The estimated probability of deep sleep for this cue, 0...1.
    public var pDeep: Double

    /// Creates an event from its parts.
    public init(time: Date, signatureID: SignatureID, level: DBFS, pDeep: Double) {
        self.time = time
        self.signatureID = signatureID
        self.level = level
        self.pDeep = pDeep
    }
}

/// The record of one night.
public struct NightSummary: Codable, Sendable {
    /// The plan the night ran on.
    public var plan: NightPlan
    /// When the user turned in.
    public var lightsOut: Date
    /// When the user fell asleep; nil if it was never detected.
    public var sleepOnset: Date?
    /// The cues played.
    public var cues: [CueEvent]
    /// The reasons cues stopped.
    public var stops: [StopReason]
    /// Sleep stages from Health; empty if no tracker wrote stages.
    public var healthStages: [SleepStageInterval]

    /// Creates a summary from its parts.
    public init(
        plan: NightPlan, lightsOut: Date, sleepOnset: Date?, cues: [CueEvent],
        stops: [StopReason], healthStages: [SleepStageInterval]
    ) {
        self.plan = plan
        self.lightsOut = lightsOut
        self.sleepOnset = sleepOnset
        self.cues = cues
        self.stops = stops
        self.healthStages = healthStages
    }
}

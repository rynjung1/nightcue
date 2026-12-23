import Foundation
import NightcueCore

/// What the cue controller did in a replayed night.
public struct ReplayResult: Sendable {
    /// A moment at which cues were told to stop.
    public struct Stop: Sendable {
        /// The time of the estimate that caused it, or, as an audio event has no time, of the last
        /// estimate before the event. Nil if there was none.
        public let time: Date?
        /// Why cues stopped.
        public let reason: StopReason
    }

    /// Every cue, in order.
    public fileprivate(set) var cues: [CueEvent] = []
    /// Every stop, in order.
    public fileprivate(set) var stops: [Stop] = []
    /// The plan's ceiling minus everything it was lowered by, but not below -160.
    public fileprivate(set) var finalCeiling: DBFS
    /// How many cues fell in deep sleep, according to every tracker that knew the stage.
    public fileprivate(set) var cuesInDeepSleep = 0
    /// How many cues fell where a tracker knew the stage. Only these say anything about timing.
    public fileprivate(set) var cuesWithKnownStage = 0

    /// The share of cues with a known stage that fell in deep sleep, 0...1.
    ///
    /// Nil if no cue has a known stage: then the night says nothing, good or bad, about whether cues
    /// met deep sleep. Show it with ``cuesWithKnownStage``, because a few cues prove little.
    public var shareInDeepSleep: Double? {
        cuesWithKnownStage > 0 ? Double(cuesInDeepSleep) / Double(cuesWithKnownStage) : nil
    }
}

/// Runs logged nights through ``CueController``, to see what it would do with them.
public enum ReplaySimulator {
    /// Gives every step of the night to a new controller, once and in order.
    ///
    /// The cues in the result are the controller's decisions, not proof of what sounded: on the night
    /// itself the audio engine can refuse a cue, or be stopped before it is heard.
    ///
    /// The estimates are those of the real night. If the controller now cues at other moments than
    /// it did then, the replay can't show how the sleeper would have responded.
    public static func run(_ night: RecordedNight) -> ReplayResult {
        var controller = CueController(plan: night.plan)
        var result = ReplayResult(finalCeiling: lowered(night.plan.ceiling, by: 0))
        var latest: SleepEstimate?
        for step in night.steps {
            let actions: [CueAction]
            switch step {
            case .estimate(let estimate):
                latest = estimate
                actions = controller.handle(estimate)
            case .event(let event):
                actions = controller.handle(event)
            }
            for action in actions {
                switch action {
                case .play(let signature, let level):
                    // Only an estimate is ever answered with a cue, so there is always a latest one.
                    guard let latest else { continue }
                    result.cues.append(
                        CueEvent(
                            time: latest.time, signatureID: signature, level: level,
                            pDeep: latest.pDeep))
                case .lowerCeiling(let decibels):
                    result.finalCeiling = lowered(result.finalCeiling, by: decibels)
                case .stopCues(let reason):
                    result.stops.append(ReplayResult.Stop(time: latest?.time, reason: reason))
                }
            }
        }
        for cue in result.cues {
            let stages = night.healthStages.filter {
                $0.stage != .unknown && $0.start <= cue.time && cue.time < $0.end
            }
            guard !stages.isEmpty else { continue }
            result.cuesWithKnownStage += 1
            if stages.allSatisfy({ $0.stage == .deep }) { result.cuesInDeepSleep += 1 }
        }
        return result
    }

    private static func lowered(_ ceiling: DBFS, by decibels: Double) -> DBFS {
        DBFS(value: max(ceiling.value - decibels, -160))
    }
}

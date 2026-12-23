import Foundation
import NightcueCore

/// A night as it was logged: the plan, everything the cue controller was given, and the sleep stages
/// that a tracker wrote, if there was one.
///
/// A real night is health data. It belongs only in `Fixtures/private/`, which git ignores; the nights in
/// `Fixtures/nights/` are made up.
///
/// It holds one start of the night. A second start on the same evening has a plan and a controller of
/// its own, so it is a recording of its own. Never join the two.
public struct RecordedNight: Codable, Sendable {
    /// One thing the controller was given.
    ///
    /// In JSON it is an object with one key: `{"estimate": {...}}` or `{"event": {...}}`.
    public enum Step: Codable, Sendable {
        case estimate(SleepEstimate)
        case event(AudioEvent)

        private enum CodingKeys: String, CodingKey {
            case estimate, event
        }

        /// Reads a step. Throws if it has both keys or neither.
        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            switch (container.contains(.estimate), container.contains(.event)) {
            case (true, false):
                self = .estimate(try container.decode(SleepEstimate.self, forKey: .estimate))
            case (false, true):
                self = .event(try container.decode(AudioEvent.self, forKey: .event))
            default:
                throw DecodingError.dataCorrupted(
                    DecodingError.Context(
                        codingPath: decoder.codingPath,
                        debugDescription: "A step needs either an estimate or an event."))
            }
        }

        /// Writes a step under its one key.
        public func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            switch self {
            case .estimate(let estimate): try container.encode(estimate, forKey: .estimate)
            case .event(let event): try container.encode(event, forKey: .event)
            }
        }
    }

    /// The plan the night ran on.
    public var plan: NightPlan
    /// What the controller was given, in the order in which it arrived.
    public var steps: [Step]
    /// Sleep stages from Health; empty if no tracker wrote any.
    public var healthStages: [SleepStageInterval]

    /// Creates a recorded night from its parts.
    public init(plan: NightPlan, steps: [Step], healthStages: [SleepStageInterval]) {
        self.plan = plan
        self.steps = steps
        self.healthStages = healthStages
    }
}

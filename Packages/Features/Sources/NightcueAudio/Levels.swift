import Foundation
import NightcueCore

/// Between levels in dBFS and gains. The only place that converts one into the other.
enum Levels {
    /// Digital silence.
    static let silence = -160.0

    /// Refuses NaN, infinite and above 0. A finite level below silence is silence.
    static func checked(_ level: DBFS) throws -> DBFS {
        guard level.value.isFinite, level.value <= 0 else { throw NightAudioError.invalidLevel }
        return DBFS(value: max(level.value, silence))
    }

    /// 0...1. Exactly 0 for silence, and for a bad level that nobody checked.
    static func gain(of level: DBFS) -> Float {
        guard level.value.isFinite, level.value <= 0, level.value > silence else { return 0 }
        return Float(pow(10, level.value / 20))
    }

    /// Always finite and in -160...0.
    static func level(ofGain gain: Double) -> DBFS {
        guard gain > 0 else { return DBFS(value: silence) }  // also NaN
        return DBFS(value: min(max(20 * log10(gain), silence), 0))
    }
}

/// The loudest that a cue may be tonight. It can only fall.
struct Ceiling: Sendable {
    private(set) var level: DBFS

    init(_ level: DBFS) throws { self.level = try Levels.checked(level) }

    /// The level itself, or the ceiling if that is lower.
    func limited(_ level: DBFS) throws -> DBFS { min(try Levels.checked(level), self.level) }

    /// Returns the new ceiling. A reduction that is negative, NaN or infinite changes nothing.
    mutating func lower(byDecibels decibels: Double) throws -> DBFS {
        guard decibels.isFinite, decibels >= 0 else {
            throw NightAudioError.invalidCeilingReduction
        }
        level = DBFS(value: max(level.value - decibels, Levels.silence))
        return level
    }
}

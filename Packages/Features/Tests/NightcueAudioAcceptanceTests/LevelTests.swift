import Foundation
import NightcueCore
import Testing

@testable import NightcueAudio

/// Task 6: levels, and a ceiling that only falls.
struct LevelTests {
    private static let bad = [Double.nan, .infinity, -.infinity, 0.001, 20]

    @Test(arguments: bad) func badLevelsAreRefused(value: Double) {
        let level = DBFS(value: value)
        #expect(throws: NightAudioError.invalidLevel) { try Levels.checked(level) }
        #expect(throws: NightAudioError.invalidLevel) { try Ceiling(level) }
        #expect(throws: NightAudioError.invalidLevel) {
            try Ceiling(DBFS(value: -40)).limited(level)
        }
        // A second guard, for a caller that forgot to check.
        #expect(Levels.gain(of: level) == 0)
    }

    @Test func veryLowLevelsCountAsSilence() throws {
        #expect(try Levels.checked(DBFS(value: -400)).value == -160)
        #expect(try Ceiling(DBFS(value: -400)).level.value == -160)
        for value in [-20.0, 0, -160] {
            #expect(try Levels.checked(DBFS(value: value)).value == value)
        }
    }

    @Test func levelsAndGainsFitTogether() {
        for (level, gain) in [(0.0, 1.0), (-20, 0.1), (-40, 0.01), (-80, 0.0001)] {
            #expect(abs(Double(Levels.gain(of: DBFS(value: level))) / gain - 1) < 1e-5)
            #expect(abs(Levels.level(ofGain: gain).value - level) < 1e-6)
        }
        // -160 is silence, not only a very small number.
        #expect(Levels.gain(of: DBFS(value: -160)) == 0)
        for gain in [0, -1, Double.nan, 1e-12] {
            #expect(Levels.level(ofGain: gain).value == -160)
        }
        #expect(Levels.level(ofGain: 2).value == 0)
        #expect(Levels.level(ofGain: .infinity).value == 0)
    }

    @Test func aLevelAboveTheCeilingBecomesTheCeiling() throws {
        let ceiling = try Ceiling(DBFS(value: -40))
        #expect(try ceiling.limited(DBFS(value: -10)).value == -40)
        #expect(try ceiling.limited(DBFS(value: -40)).value == -40)
        #expect(try ceiling.limited(DBFS(value: -55)).value == -55)
        #expect(try ceiling.limited(DBFS(value: -400)).value == -160)
    }

    @Test func theCeilingOnlyFalls() throws {
        var ceiling = try Ceiling(DBFS(value: -40))
        for reduction in [-3, -0.001, Double.nan, .infinity, -.infinity] {
            #expect(throws: NightAudioError.invalidCeilingReduction) {
                try ceiling.lower(byDecibels: reduction)
            }
            #expect(ceiling.level.value == -40)
        }
        #expect(try ceiling.lower(byDecibels: 0).value == -40)
        #expect(try ceiling.lower(byDecibels: 6).value == -46)
        #expect(ceiling.level.value == -46)
        #expect(try ceiling.lower(byDecibels: 1_000).value == -160)
        #expect(try ceiling.lower(byDecibels: 6).value == -160)
    }
}

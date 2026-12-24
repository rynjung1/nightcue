import Foundation
import NightcueCore
import NightcuePolicy
import Testing

// Tasks 8 and 9: estimates that repeat a time, and stirring at a time that says nothing about the last cue.

@Test func aRepeatedEstimateCountsOnce() {
    var night = NightRig(makePlan())
    night.sleep(from: 0, to: 900, pDeep: 0.85)
    for _ in 0..<200 { night.estimate(at: 900) }
    #expect(night.cues.isEmpty)
    // The last 4 minutes reach an average of 0.9 when a third of them is at 1.
    night.sleep(from: 905, to: 1_100)
    #expect(night.cues.first?.time == 975)
}

@Test(arguments: [(0.9, 0.5, false), (0.5, 0.9, true)])
func theNewestOfTwoEstimatesForOneMomentCounts(older: Double, newer: Double, cues: Bool) {
    var night = NightRig(makePlan())
    night.sleep(from: 0, to: 895, pDeep: 0.9)
    night.estimate(at: 895, pDeep: older)
    night.estimate(at: 895, pDeep: newer)
    #expect(night.estimate(at: 900, pDeep: 0.9).isEmpty != cues)
}

@Test(arguments: [.nan, -.infinity, 5_000, 1_200, 10] as [TimeInterval])
func stirringAtAnUnclearTimeAfterACueLowersTheCeiling(time: TimeInterval) {
    var night = NightRig(makePlan(window: 900...100_000))
    night.sleep(from: 0, to: 1_000)
    #expect(night.cues.last?.level == -40)
    #expect(
        night.estimate(at: time, stirring: true)
            == [.stopCues(.stirring), .lowerCeiling(byDecibels: 3)])
    let calm = time.isFinite ? max(time, 1_000) : 1_000
    night.sleep(from: calm + 5, to: calm + 1_000)
    #expect(night.cues.last?.level == -43)
}

@Test func calmAfterAJumpStillCountsTowardsTheMinute() {
    // The last cue is at 990. After the jump it takes until 5,055 to observe the rest of the minute.
    for (time, lowers) in [(5_020.0, true), (5_055, true), (5_060, false)] {
        var night = NightRig(makePlan(window: 900...100_000))
        night.sleep(from: 0, to: 1_000)
        night.sleep(from: 5_000, to: time)
        let answer = night.estimate(at: time, stirring: true)
        #expect(answer.contains(.lowerCeiling(byDecibels: 3)) == lowers, "at \(time) s")
    }
}

@Test func observingGoesOnAfterAnEstimateWithoutATime() {
    // 5 s are observed up to 995, then nothing until 1,005.
    for (time, lowers) in [(1_060.0, true), (1_065, false)] {
        var night = NightRig(makePlan())
        night.sleep(from: 0, to: 1_000)
        night.estimate(at: .nan)
        night.sleep(from: 1_005, to: time)
        let answer = night.estimate(at: time, stirring: true)
        #expect(answer.contains(.lowerCeiling(byDecibels: 3)) == lowers, "at \(time) s")
    }
}

@Test(arguments: [(1_005.0, true), (1_050, true), (1_055, false)])
func anEstimateOutOfOrderDoesNotCountTheSameSecondsTwice(time: TimeInterval, lowers: Bool) {
    var night = NightRig(makePlan())
    // The last cue is at 990. Light sleep, so that no new one starts the minute again.
    night.sleep(from: 0, to: 1_000)
    for late in [1_000.0, 945, 1_000, 960, 1_000] { night.estimate(at: late, pDeep: 0) }
    night.sleep(from: 1_005, to: time, pDeep: 0)
    let answer = night.estimate(at: time, stirring: true)
    #expect(answer.contains(.lowerCeiling(byDecibels: 3)) == lowers)
}

@Test func aNewCueCountsFromItsOwnTimeAfterOneEstimateFarAhead() {
    for (time, lowers) in [(1_305.0, true), (1_310, false)] {
        var night = NightRig(makePlan())
        night.sleep(from: 0, to: 1_000)
        night.estimate(at: 5_000)
        night.sleep(from: 1_005, to: 1_250)
        #expect(night.cues.last?.time == 1_245)
        night.sleep(from: 1_250, to: time, pDeep: 0)
        let answer = night.estimate(at: time, stirring: true)
        #expect(answer.contains(.lowerCeiling(byDecibels: 3)) == lowers, "at \(time) s")
    }
}

import Foundation
import NightcueCore
import NightcuePolicy
import Testing

// Task 2: what a disturbance costs, and when cues return.

private let lower = CueAction.lowerCeiling(byDecibels: 3)

/// A night that cues every 10 s from 900, up to and including 990.
private func cueingNight(_ plan: NightPlan = makePlan()) -> NightRig {
    var night = NightRig(plan)
    night.sleep(from: 0, to: 1_000)
    return night
}

@Test func oneDisturbanceLowersTheCeilingOnce() {
    var night = cueingNight()
    #expect(night.estimate(at: 1_000, stirring: true) == [.stopCues(.stirring), lower])
    #expect(night.estimate(at: 1_005, stirring: true) == [.stopCues(.stirring)])
    #expect(night.estimate(at: 1_010, stirring: true) == [.stopCues(.stirring)])
    night.sleep(from: 1_015, to: 1_500)
    let after = night.cues.filter { $0.time > 1_000 }
    #expect(after.first?.time == 1_310)
    #expect(after.allSatisfy { $0.level == -43 })
}

/// ws3 reports stirring for as long as the phone is unlocked.
@Test func tenMinutesOfStirringLowerTheCeilingOnce() {
    var night = cueingNight()
    #expect(night.estimate(at: 1_000, stirring: true) == [.stopCues(.stirring), lower])
    for time in stride(from: 1_005.0, through: 1_600, by: 5) {
        #expect(night.estimate(at: time, stirring: true) == [.stopCues(.stirring)])
    }
    night.sleep(from: 1_605, to: 2_000)
    let after = night.cues.filter { $0.time >= 1_000 }
    #expect(after.first?.time == 1_900)
    #expect(after.first?.level == -43)
}

@Test func everyDisturbanceTakesThreeMoreDecibels() {
    var night = cueingNight()
    for (count, time) in [1_000.0, 2_000, 3_000].enumerated() {
        #expect(night.estimate(at: time, stirring: true) == [.stopCues(.stirring), lower])
        night.sleep(from: time + 5, to: time + 1_000)
        #expect(night.cues.last?.level == -40 - 3 * Double(count + 1))
        #expect((night.cues.last?.time ?? 0) > time)
    }
}

@Test(arguments: [(1_050.0, true), (1_051, false)])
func onlyACueInTheLastMinuteCounts(time: TimeInterval, lowers: Bool) {
    var night = cueingNight()
    night.sleep(from: 1_000, to: 1_050, pDeep: 0)
    let answer = night.estimate(at: time, stirring: true)
    #expect(answer == (lowers ? [.stopCues(.stirring), lower] : [.stopCues(.stirring)]))
}

@Test func aLongerIntervalLooksBackOneInterval() {
    var night = NightRig(makePlan(interval: 120))
    night.sleep(from: 0, to: 1_110)
    #expect(night.cues.last?.time == 1_020)
    #expect(night.estimate(at: 1_110, stirring: true).contains(lower))
}

@Test func stirringBeforeTheFirstCueOnlyDelaysIt() {
    var night = NightRig(makePlan())
    night.sleep(from: 0, to: 700)
    #expect(night.estimate(at: 700, stirring: true) == [.stopCues(.stirring)])
    night.sleep(from: 705, to: 1_100)
    #expect(night.cues.first?.time == 1_000)
    #expect(night.cues.first?.level == -40)
}

@Test func stirringWithALostSignalLowersAfterBothStops() {
    var night = cueingNight()
    let answer = night.estimate(at: 1_000, stirring: true, signalOK: false)
    #expect(answer == [.stopCues(.stirring), .stopCues(.signalLost), lower])
}

@Test func onlyStirringLowersTheCeiling() {
    var night = cueingNight()
    #expect(night.estimate(at: 1_000, signalOK: false) == [.stopCues(.signalLost)])
    #expect(night.event(.interruptionBegan, at: 1_001) == [.stopCues(.interrupted)])
    #expect(night.event(.interruptionEnded, at: 1_002) == [])
    night.sleep(from: 1_005, to: 1_500)
    #expect(night.cues.last?.level == -40)
    #expect(night.event(.routeChanged, at: 1_500) == [.stopCues(.routeChanged)])
}

@Test func theCeilingStopsAtSilence() {
    var night = cueingNight(makePlan(ceiling: -158))
    #expect(night.estimate(at: 1_000, stirring: true).contains(lower))
    night.sleep(from: 1_005, to: 1_400)
    #expect(night.cues.last?.level == -160)
}

@Test func cuesReturnFiveMinutesAfterAnInterruptionEnds() {
    var night = cueingNight()
    night.event(.interruptionBegan, at: 1_000)
    night.sleep(from: 1_000, to: 1_600)
    night.event(.interruptionEnded, at: 1_600)
    night.sleep(from: 1_600, to: 2_000)
    let after = night.cues.filter { $0.time >= 1_000 }
    #expect(after.first?.time == 1_900)
    #expect(after.first?.level == -40)
}

@Test func stirringAfterAnInterruptionStartsTheWaitAgain() {
    var night = cueingNight()
    night.event(.interruptionBegan, at: 1_000)
    night.event(.interruptionEnded, at: 1_060)
    night.sleep(from: 1_060, to: 1_200)
    #expect(night.estimate(at: 1_200, stirring: true) == [.stopCues(.stirring)])
    night.sleep(from: 1_205, to: 1_600)
    #expect(night.cues.first { $0.time >= 1_000 }?.time == 1_500)
}

@Test func aSignalLostDuringACallDoesNotEndTheCall() {
    var night = cueingNight()
    night.event(.interruptionBegan, at: 1_000)
    for time in stride(from: 1_000.0, to: 1_100, by: 5) {
        night.estimate(at: time, signalOK: false)
    }
    night.sleep(from: 1_100, to: 2_000)
    #expect(night.cues(from: 1_000, to: 2_000) == 0)
    night.event(.interruptionEnded, at: 2_000)
    night.sleep(from: 2_000, to: 2_400)
    #expect(night.cues.first { $0.time >= 1_000 }?.time == 2_300)
}

@Test func aClockThatGoesBackDoesNotShortenTheWait() {
    var night = cueingNight()
    night.estimate(at: 1_000, stirring: true)
    night.sleep(from: 800, to: 810)
    // This one is earlier, so it must not replace the wait that began at 1,000.
    night.estimate(at: 810, stirring: true)
    night.sleep(from: 815, to: 1_400)
    #expect(night.cues.first { $0.time >= 1_000 }?.time == 1_300)
}

// Task 2b: only minutes that were observed count towards the 5.

@Test func aSignalLostAfterStirringStartsTheFiveMinutesAgain() {
    var night = cueingNight()
    night.estimate(at: 1_000, stirring: true)
    for time in stride(from: 1_005.0, to: 1_240, by: 5) {
        night.estimate(at: time, signalOK: false)
    }
    night.sleep(from: 1_240, to: 1_700)
    #expect(night.cues.first { $0.time >= 1_000 }?.time == 1_540)
}

@Test func anOldEstimateAfterACallDoesNotShortenTheWait() {
    var night = cueingNight()
    night.event(.interruptionBegan, at: 1_000)
    night.event(.interruptionEnded, at: 1_600)
    // The stall is noticed late, and still has the time of the last sample before the call.
    night.estimate(at: 1_000, signalOK: false)
    night.sleep(from: 1_600, to: 2_000)
    #expect(night.cues.first { $0.time >= 1_000 }?.time == 1_900)
}

@Test func estimatesThatStopAfterStirringStartTheFiveMinutesAgain() {
    var night = cueingNight()
    night.estimate(at: 1_000, stirring: true)
    night.sleep(from: 1_100, to: 1_600)
    #expect(night.cues.first { $0.time >= 1_000 }?.time == 1_400)
}

@Test func theCapCountsAcrossDisturbances() {
    var night = NightRig(makePlan(maxCueTime: 300))
    for time in stride(from: 0.0, to: 10_000, by: 5) {
        night.estimate(at: time, stirring: time >= 1_000 && Int(time) % 1_000 == 0)
    }
    #expect(night.cues.count == 30)
}

import Foundation
import NightcueCore
import NightcuePolicy
import Testing

// Task 1: which sound plays, how loud, and plans that must stay silent.

@Test func soundsFollowTheirWeightsAllNight() {
    let weights = [("sig-01", 0.5), ("sig-02", 0.3), ("sig-03", 0.2)]
    var night = NightRig(makePlan(weights))
    night.sleep(from: 0, to: 3_000)
    #expect(night.cues.count == 180)
    for (sound, weight) in weights {
        var played = 0
        for (index, cue) in night.cues.enumerated() {
            if cue.sound == sound { played += 1 }
            let share = weight * Double(index + 1)
            #expect(abs(Double(played) - share) < 2, "\(sound) after \(index + 1) cues")
        }
    }
}

@Test func equalSoundsTakeTurnsInPlanOrder() {
    var night = NightRig(makePlan([("sig-02", 0.5), ("sig-01", 0.5)]))
    night.sleep(from: 0, to: 1_000)
    #expect(night.cues.prefix(4).map(\.sound) == ["sig-02", "sig-01", "sig-02", "sig-01"])
}

@Test func anAdaptationNightPlaysOnlyTheControlSound() {
    var night = NightRig(makePlan([], adaptation: true))
    night.sleep(from: 0, to: 3_000)
    #expect(night.cues.count == 180)
    #expect(Set(night.cues.map(\.sound)) == ["sig-control"])
}

@Test func aNightWithoutSubjectsIsSilent() {
    var night = NightRig(makePlan([]))
    night.sleep(from: 0, to: 11_400)
    #expect(night.cues.isEmpty)
}

@Test func aSoundWithoutAUsableWeightNeverPlays() {
    var night = NightRig(
        makePlan([("zero", 0), ("nan", .nan), ("below", -1), ("huge", .infinity), ("sig-01", 1)]))
    night.sleep(from: 0, to: 2_000)
    #expect(Set(night.cues.map(\.sound)) == ["sig-01"])
}

@Test func aCeilingBelowSilenceCountsAsSilence() {
    var night = NightRig(makePlan(ceiling: -200))
    night.sleep(from: 0, to: 1_000)
    #expect(!night.cues.isEmpty)
    #expect(night.cues.allSatisfy { $0.level == -160 })
}

@Test(arguments: [
    makePlan(ceiling: .nan), makePlan(ceiling: .infinity), makePlan(ceiling: 0.1),
    makePlan(interval: 0), makePlan(interval: -10), makePlan(interval: .nan),
    makePlan(interval: .infinity), makePlan(maxCueTime: 0), makePlan(maxCueTime: 9),
    makePlan(maxCueTime: -1), makePlan(maxCueTime: .nan), makePlan(maxCueTime: .infinity),
])
func aPlanWithoutUsableLimitsIsSilentButStillStops(plan: NightPlan) {
    var night = NightRig(plan)
    night.sleep(from: 0, to: 3_000)
    #expect(night.cues.isEmpty)
    #expect(night.estimate(at: 3_000, stirring: true).contains(.stopCues(.stirring)))
}

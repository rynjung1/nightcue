import Foundation
import NightcueCore
import NightcuePolicy
import NightcueTestSupport
import Testing

// Task 1: when the controller cues, and when it stops for good.

@Test func controllerPassesTheConformanceSuite() async {
    let violations = await CueControllingConformance.run { CueController(plan: $0) }
    #expect(violations.isEmpty, "\(violations)")
}

@Test func aCalmNightHasEveryCueTheCapAllows() {
    var night = NightRig(makePlan())
    night.sleep(from: -1_200, to: 11_400)
    #expect(night.cues.map(\.time) == (0..<180).map { 900 + Double($0) * 10 })
    #expect(night.cues.allSatisfy { $0.level == -40 })
    #expect(night.stops.map(\.reason) == [.capReached])
    // The last cue starts at 2,690 and may sound until the next one would have started.
    #expect(night.stops.first?.time == 2_700)
}

@Test func theWindowEndsTheNightForGood() {
    var night = NightRig(makePlan(window: 900...1_200))
    night.sleep(from: 0, to: 2_000)
    #expect(night.cues.first?.time == 900)
    #expect(night.cues.last?.time == 1_200)
    #expect(night.stops.map(\.reason) == [.windowEnded])
    #expect(night.stops.first?.time == 1_205)
    // A later onset would open the window again.
    night.sleep(from: 2_000, to: 4_000, onset: onset + 1_000)
    #expect(night.cues.last?.time == 1_200)
    #expect(night.stops.count == 1)
}

@Test func nothingPlaysWithoutAnOnset() {
    var night = NightRig(makePlan())
    night.sleep(from: 0, to: 11_400, onset: nil)
    #expect(night.cues.isEmpty)
}

@Test(arguments: [(0.89, false), (0.9, true), (1.0, true)])
func theAverageMustReach90Percent(pDeep: Double, cues: Bool) {
    var night = NightRig(makePlan())
    night.sleep(from: 0, to: 2_000, pDeep: pDeep)
    #expect(night.cues.isEmpty == !cues)
}

@Test(arguments: [(0.84, false), (0.85, true)])
func theLatestEstimateMustReach85Percent(pDeep: Double, cues: Bool) {
    var night = NightRig(makePlan())
    night.sleep(from: 0, to: 1_000)
    night.estimate(at: 1_000, pDeep: pDeep)
    #expect((night.cues(from: 1_000, to: 1_001) == 1) == cues)
}

@Test func theAverageCoversFourMinutesAndNoMore() {
    var night = NightRig(makePlan())
    // Light sleep until 1,000. The average passes 0.9 when a tenth of 4 minutes is left of it.
    night.sleep(from: 0, to: 1_000, pDeep: 0)
    night.sleep(from: 1_000, to: 2_000)
    let first = night.cues.first?.time ?? 0
    #expect((1_205...1_225).contains(first), "first cue at \(first)")
}

@Test func fourMinutesOfEstimatesComeBeforeTheFirstCue() {
    var night = NightRig(makePlan())
    night.sleep(from: 1_000, to: 1_300)
    let first = night.cues.first?.time ?? 0
    #expect((1_240...1_250).contains(first), "first cue at \(first)")
}

@Test func aLostSignalStartsTheFourMinutesAgain() {
    var night = NightRig(makePlan())
    night.sleep(from: 0, to: 1_000)
    #expect(night.estimate(at: 1_000, signalOK: false) == [.stopCues(.signalLost)])
    night.sleep(from: 1_005, to: 1_300)
    let next = night.cues.first { $0.time > 1_000 }?.time ?? 0
    #expect((1_245...1_255).contains(next), "next cue at \(next)")
}

@Test func missingEstimatesStartTheFourMinutesAgain() {
    var night = NightRig(makePlan())
    night.sleep(from: 0, to: 1_000)
    night.sleep(from: 1_100, to: 1_400)
    let next = night.cues.first { $0.time > 1_000 }?.time ?? 0
    #expect((1_340...1_350).contains(next), "next cue at \(next)")
}

@Test func estimatesHalfAMinuteApartAreEnough() {
    var night = NightRig(makePlan())
    night.sleep(from: 0, to: 2_000, every: 30)
    #expect(night.cues.first?.time == 900)
}

@Test(arguments: [Double.nan, .infinity, -0.1, 1.1])
func anImpossibleProbabilityNeverCues(pDeep: Double) {
    var night = NightRig(makePlan())
    night.sleep(from: 0, to: 1_000)
    let before = night.cues.count
    night.estimate(at: 1_000, pDeep: pDeep)
    night.sleep(from: 1_005, to: 1_200)
    #expect(night.cues.count == before)
    night.sleep(from: 1_200, to: 1_300)
    #expect(night.cues.count > before)
}

@Test func anEstimateThatIsNotNewerNeverCues() {
    var night = NightRig(makePlan(interval: 1))
    night.sleep(from: 0, to: 1_000)
    let before = night.cues.count
    night.estimate(at: 995)
    night.estimate(at: 950)
    #expect(night.cues.count == before)
    #expect(night.estimate(at: 940, stirring: true).contains(.stopCues(.stirring)))
}

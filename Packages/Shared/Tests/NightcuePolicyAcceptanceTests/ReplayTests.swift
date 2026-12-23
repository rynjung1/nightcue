import Foundation
import NightcueCore
import NightcuePolicy
import Testing

// Task 5: a logged night through the controller, compared with sleep stages.

private func estimate(_ time: TimeInterval, pDeep: Double = 1, stirring: Bool = false)
    -> RecordedNight.Step
{
    .estimate(
        SleepEstimate(
            time: onset + time, sleepOnset: onset, pDeep: pDeep, stirring: stirring, signalOK: true)
    )
}

private func calm(from start: TimeInterval, to end: TimeInterval) -> [RecordedNight.Step] {
    stride(from: start, to: end, by: 5).map { estimate($0) }
}

private func stage(_ stage: SleepStage, _ start: TimeInterval, _ end: TimeInterval)
    -> SleepStageInterval
{
    SleepStageInterval(start: onset + start, end: onset + end, stage: stage)
}

/// Cues at 900, 910 and so on, up to and including 990.
private func tenCues(_ stages: [SleepStageInterval]) -> ReplayResult {
    ReplaySimulator.run(
        RecordedNight(plan: makePlan(), steps: calm(from: 0, to: 1_000), healthStages: stages))
}

@Test func aReplayCuesLikeTheNightItself() {
    let plan = makePlan([("sig-01", 0.5), ("sig-02", 0.5)])
    let result = ReplaySimulator.run(
        RecordedNight(plan: plan, steps: calm(from: 0, to: 3_000), healthStages: []))
    #expect(result.cues.map(\.time) == (0..<180).map { onset + 900 + Double($0) * 10 })
    #expect(result.cues.prefix(3).map(\.signatureID.rawValue) == ["sig-01", "sig-02", "sig-01"])
    #expect(result.cues.allSatisfy { $0.level.value == -40 && $0.pDeep == 1 })
    #expect(result.stops.map(\.reason) == [.capReached])
    #expect(result.stops.first?.time == onset + 2_700)
    #expect(result.finalCeiling.value == -40)
}

@Test func disturbancesAndEventsAreReplayedInOrder() {
    let steps =
        [.event(.interruptionBegan), .event(.interruptionEnded)] + calm(from: 0, to: 1_000)
        + [estimate(1_000, pDeep: 0.5, stirring: true)] + calm(from: 1_005, to: 1_400)
        + [.event(.routeChanged)] + calm(from: 1_400, to: 2_000)
    let result = ReplaySimulator.run(
        RecordedNight(plan: makePlan(), steps: steps, healthStages: []))
    #expect(result.stops.map(\.reason) == [.interrupted, .stirring, .routeChanged])
    // An event has no time of its own: it gets that of the estimate before it.
    #expect(result.stops.map(\.time) == [nil, onset + 1_000, onset + 1_395])
    #expect(result.finalCeiling.value == -43)
    #expect(result.cues.last?.time == onset + 1_390)
    #expect(result.cues.last?.level.value == -43)
}

@Test func everyLoweringCountsInTheFinalCeiling() {
    let steps =
        calm(from: 0, to: 1_000) + [estimate(1_000, stirring: true)]
        + calm(from: 1_005, to: 2_000) + [estimate(2_000, stirring: true)]
        + calm(from: 2_005, to: 2_500)
    let result = ReplaySimulator.run(
        RecordedNight(plan: makePlan(), steps: steps, healthStages: []))
    #expect(result.finalCeiling.value == -46)
    #expect(result.cues.last?.level.value == -46)
}

@Test func theFinalCeilingStopsAtSilence() {
    let steps = calm(from: 0, to: 1_000) + [estimate(1_000, stirring: true)]
    let result = ReplaySimulator.run(
        RecordedNight(plan: makePlan(ceiling: -158), steps: steps, healthStages: []))
    #expect(result.finalCeiling.value == -160)
}

@Test func theShareCountsCuesInDeepSleep() {
    // Cues at 900, 910 and 920 are deep; the one at 930, where deep sleep ends, is not.
    let result = tenCues([stage(.core, 0, 900), stage(.deep, 900, 930), stage(.rem, 930, 2_000)])
    #expect(result.cuesInDeepSleep == 3)
    #expect(result.cuesWithKnownStage == 10)
    #expect(result.shareInDeepSleep == 0.3)
}

@Test func onlyCuesWithAKnownStageCount() {
    let result = tenCues([
        stage(.deep, 880, 920), stage(.awake, 920, 940), stage(.unknown, 940, 950),
    ])
    #expect(result.cues.count == 10)
    #expect(result.cuesInDeepSleep == 2)
    #expect(result.cuesWithKnownStage == 4)
    #expect(result.shareInDeepSleep == 0.5)
}

@Test func aNightWithoutStagesIsUnverified() {
    for stages in [[], [stage(.unknown, 0, 2_000)], [stage(.deep, 5_000, 6_000)]] {
        let result = tenCues(stages)
        #expect(result.cues.count == 10)
        #expect(result.cuesWithKnownStage == 0)
        #expect(result.shareInDeepSleep == nil)
    }
}

@Test func stagesThatDisagreeAreNotDeepSleep() {
    let deep = stage(.deep, 0, 2_000)
    let light = stage(.core, 945, 2_000)
    for stages in [[deep, light], [light, deep]] {
        let result = tenCues(stages)
        #expect(result.cuesInDeepSleep == 5)
        #expect(result.cuesWithKnownStage == 10)
    }
    // Two sources that agree, or one that doesn't know, change nothing.
    #expect(tenCues([deep, deep, stage(.unknown, 0, 2_000)]).shareInDeepSleep == 1)
}

@Test func anEmptyNightGivesAnEmptyResult() {
    let result = ReplaySimulator.run(
        RecordedNight(plan: makePlan(), steps: [], healthStages: [stage(.deep, 0, 100)]))
    #expect(result.cues.isEmpty)
    #expect(result.stops.isEmpty)
    #expect(result.shareInDeepSleep == nil)
    #expect(result.finalCeiling.value == -40)
}

@Test func aRecordedNightSurvivesBeingSaved() throws {
    let steps = calm(from: 0, to: 1_000) + [.event(.routeChanged), estimate(1_000, stirring: true)]
    let night = RecordedNight(
        plan: makePlan(), steps: steps,
        healthStages: [stage(.deep, 0, 950), stage(.core, 950, 2_000)])
    let saved = try JSONEncoder().encode(night)
    let again = try JSONDecoder().decode(RecordedNight.self, from: saved)
    #expect(again.steps.count == steps.count)
    let (before, after) = (ReplaySimulator.run(night), ReplaySimulator.run(again))
    #expect(after.cues.map(\.time) == before.cues.map(\.time))
    #expect(after.stops.map(\.reason) == before.stops.map(\.reason))
    #expect(after.shareInDeepSleep == 0.5)
    #expect(after.finalCeiling == before.finalCeiling)
}

/// The format of the files in Fixtures/nights must not drift.
@Test func theFileFormatIsFixed() throws {
    let text = """
        {"plan": {"night": 700000000, "cued": [{"subjectID":
        "00000000-0000-0000-0000-000000000001", "signatureID": "sig-01", "weight": 1}],
        "isAdaptationNight": false, "controlSignature": "sig-control", "cueWindow": [900, 10800],
        "cueInterval": 10, "maxCueTime": 1800, "ceiling": {"value": -40}},
        "steps": [
        {"estimate": {"time": 700020000, "sleepOnset": 700019000, "pDeep": 0.5,
        "stirring": true, "signalOK": true}},
        {"event": {"routeChanged": {}}}],
        "healthStages": [{"start": 700019000, "end": 700021000, "stage": "deep"}]}
        """
    let night = try JSONDecoder().decode(RecordedNight.self, from: Data(text.utf8))
    let result = ReplaySimulator.run(night)
    #expect(result.stops.map(\.reason) == [.stirring, .routeChanged])
    let time = Date(timeIntervalSinceReferenceDate: 700_020_000)
    #expect(result.stops.map(\.time) == [time, time])
}

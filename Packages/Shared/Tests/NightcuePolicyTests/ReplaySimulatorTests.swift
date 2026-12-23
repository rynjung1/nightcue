import Foundation
import NightcueCore
import NightcuePolicy
import Testing

// What the acceptance tests leave open: broken files, and stops that come together.

private let onset = Date(timeIntervalSinceReferenceDate: 700_000_000)

private let plan = NightPlan(
    night: onset - 20_000,
    cued: [SubjectWeight(subjectID: UUID(), signatureID: SignatureID(rawValue: "a"), weight: 1)],
    uncuedControl: nil, isAdaptationNight: false,
    controlSignature: SignatureID(rawValue: "control"), cueWindow: 900...10_800,
    cueInterval: 10, maxCueTime: 1_800, ceiling: DBFS(value: -40))

private func estimate(_ time: TimeInterval, stirring: Bool = false, signalOK: Bool = true)
    -> SleepEstimate
{
    SleepEstimate(
        time: onset + time, sleepOnset: onset, pDeep: 1, stirring: stirring, signalOK: signalOK)
}

@Test func aStepIsWrittenUnderOneKey() throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    func text(_ step: RecordedNight.Step) throws -> String {
        String(decoding: try encoder.encode(step), as: UTF8.self)
    }
    #expect(try text(.event(.routeChanged)) == #"{"event":{"routeChanged":{}}}"#)
    #expect(
        try text(.estimate(estimate(0))) == #"{"estimate":{"pDeep":1,"signalOK":true,"#
            + #""sleepOnset":700000000,"stirring":false,"time":700000000}}"#)
}

@Test(arguments: [
    "{}", "[]", "null", #"{"estimate": {}}"#, #"{"event": {}}"#, #"{"event": {"unknown": {}}}"#,
    #"{"estimate": null}"#, #"{"other": {"routeChanged": {}}}"#,
    #"{"event": {"routeChanged": {}}, "estimate": {"time": 0, "pDeep": 1, "stirring": false, "#
        + #""signalOK": true}}"#,
])
func aBrokenStepThrows(text: String) {
    #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(RecordedNight.Step.self, from: Data(text.utf8))
    }
}

@Test func aWindowThatEndsBeforeItStartsThrows() throws {
    let night = RecordedNight(plan: plan, steps: [], healthStages: [])
    let text = String(decoding: try JSONEncoder().encode(night), as: UTF8.self)
    let broken = text.replacingOccurrences(of: "[900,10800]", with: "[10800,900]")
    #expect(broken != text)
    #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(RecordedNight.self, from: Data(broken.utf8))
    }
}

@Test func stopsThatComeTogetherAreAllKept() {
    let steps = [RecordedNight.Step.estimate(estimate(10_801, stirring: true, signalOK: false))]
    let result = ReplaySimulator.run(RecordedNight(plan: plan, steps: steps, healthStages: []))
    #expect(result.stops.map(\.reason) == [.stirring, .signalLost, .windowEnded])
    #expect(result.stops.allSatisfy { $0.time == onset + 10_801 })
}

@Test func aStageThatEndsBeforeItStartsCoversNothing() {
    let steps = stride(from: 0.0, to: 1_000, by: 5).map {
        RecordedNight.Step.estimate(estimate($0))
    }
    let stage = SleepStageInterval(start: onset + 2_000, end: onset, stage: .deep)
    let result = ReplaySimulator.run(
        RecordedNight(plan: plan, steps: steps, healthStages: [stage]))
    #expect(result.cues.count == 10)
    #expect(result.shareInDeepSleep == nil)
}

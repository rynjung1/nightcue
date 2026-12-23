import Foundation
import NightcueCore
import NightcuePolicy
import ReplayReport
import Testing

// Every night here is made up.

private let onset = Date(timeIntervalSinceReferenceDate: 700_000_000)

private func estimate(_ time: TimeInterval, stirring: Bool = false) -> RecordedNight.Step {
    .estimate(
        SleepEstimate(
            time: onset + time, sleepOnset: onset, pDeep: 1, stirring: stirring, signalOK: true))
}

private func calm(from start: TimeInterval, to end: TimeInterval) -> [RecordedNight.Step] {
    stride(from: start, to: end, by: 5).map { estimate($0) }
}

private func night(
    _ steps: [RecordedNight.Step], stages: [SleepStageInterval] = [], ceiling: Double = -47
) -> RecordedNight {
    let plan = NightPlan(
        night: onset - 20_000,
        cued: [
            SubjectWeight(
                subjectID: UUID(), signatureID: SignatureID(rawValue: "sig-secret"), weight: 1)
        ],
        uncuedControl: nil, isAdaptationNight: false,
        controlSignature: SignatureID(rawValue: "control"), cueWindow: 900...10_800,
        cueInterval: 10, maxCueTime: 1_800, ceiling: DBFS(value: ceiling))
    return RecordedNight(plan: plan, steps: steps, healthStages: stages)
}

/// Runs the tool on files that exist only here. A nil is a file that can't be read.
private func run(_ files: [Data?]) -> (code: Int32, shown: String, errors: String) {
    var (shown, errors) = ("", "")
    let code = ReplayReport.run(
        files.indices.map { "/secret/\($0)" },
        read: { path in Int(path.dropFirst(8)).flatMap { files[$0] } },
        show: { shown += $0 + "\n" }, complain: { errors += $0 + "\n" })
    return (code, shown, errors)
}

private func run(_ night: RecordedNight) throws -> [String] {
    let answer = run([try JSONEncoder().encode(night)])
    #expect(answer.code == 0)
    #expect(answer.errors.isEmpty)
    return answer.shown.components(separatedBy: "\n")
}

/// Cues at 900, 910 and so on up to 990, then stirring twice and a route change.
private let disturbed =
    calm(from: 0, to: 1_000) + [estimate(1_000, stirring: true), estimate(1_005, stirring: true)]
    + [.event(.routeChanged)]

@Test func aNightIsShownInFiveLinesAndAnEmptyOne() throws {
    let stages = [
        SleepStageInterval(start: onset, end: onset + 930, stage: .deep),
        SleepStageInterval(start: onset + 930, end: onset + 2_000, stage: .core),
    ]
    #expect(
        try run(night(disturbed, stages: stages)) == [
            "Night 1",
            "cues: 10, from 15.0 to 16.5 min after the first estimate",
            "stops: stirring 2, routeChanged 1",
            "ceiling: lowered by 3.0 dB",
            "deep sleep: 3 of 10 cues with a known stage (30%)",
            "", "",
        ])
}

@Test func anEmptyNightSaysSo() throws {
    #expect(
        try run(night([])) == [
            "Night 1", "cues: 0", "stops: none", "ceiling: not lowered", "deep sleep: unverified",
            "", "",
        ])
}

@Test func timesCountFromTheFirstEstimateNotFromOnset() throws {
    let steps = [RecordedNight.Step.event(.interruptionEnded)] + calm(from: -600, to: 905)
    #expect(try run(night(steps))[1] == "cues: 1, from 25.0 to 25.0 min after the first estimate")
}

@Test func theCeilingOnlyDropsToSilence() throws {
    #expect(try run(night(disturbed, ceiling: -158))[3] == "ceiling: lowered by 2.0 dB")
    #expect(try run(night(disturbed, ceiling: -200))[3] == "ceiling: not lowered")
}

@Test func aFileThatIsNoNightDoesNotHideTheOthers() throws {
    let good = try JSONEncoder().encode(night([]))
    let answer = run([good, nil, Data(#"{"plan": "sig-secret"}"#.utf8), Data(), good])
    #expect(answer.code == 1)
    #expect(
        answer.errors == """
            Night 2: not a recorded night
            Night 3: not a recorded night
            Night 4: not a recorded night

            """)
    let titles = answer.shown.components(separatedBy: "\n").filter { $0.hasPrefix("Night") }
    #expect(titles == ["Night 1", "Night 5"])
}

@Test func withoutFilesItSaysHowToUseIt() {
    let answer = run([])
    #expect(answer.code == 2)
    #expect(answer.shown.isEmpty)
    #expect(answer.errors == "usage: replay <file>...\n")
}

@Test func nothingPrivateIsShown() throws {
    let answer = run([
        try JSONEncoder().encode(night(disturbed)), Data("sig-secret".utf8), nil,
    ])
    for secret in ["secret", "47", "50", "2023", "700", "/"] {
        #expect(!(answer.shown + answer.errors).contains(secret), "\(secret)")
    }
}

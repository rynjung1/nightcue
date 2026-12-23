import Foundation
import NightcueCore
import NightcuePolicy
import Testing

// What the acceptance tests leave open: rounding, odd dates, and ties that must not depend on order.

/// A fraction that `Date` can't hold exactly.
private let evening = Date(timeIntervalSince1970: 1_700_000_000.1)

private func subject(_ number: Int, sound: String? = nil) -> Subject {
    Subject(
        id: UUID(uuidString: "00000000-0000-0000-0000-00000000000\(number)") ?? UUID(),
        name: "Subject \(number)", signatureID: SignatureID(rawValue: sound ?? "s\(number)"),
        studyApps: [], schedule: [])
}

private func session(_ number: Int, seconds: Double, at start: Date = evening) -> StudySession {
    StudySession(
        id: UUID(), app: .paper, subjectID: subject(number).id, subjectConfirmed: true,
        mode: .alone, start: start, end: start + seconds)
}

private func plan(
    _ sessions: [StudySession], subjects: [Subject] = (0..<4).map { subject($0) },
    history: [NightSummary] = [past(evening - 86_400, cued: 3, control: nil)]
) -> NightPlan {
    NightPlanner(controlSignature: SignatureID(rawValue: "control")).plan(
        night: evening, sessions: sessions, subjects: subjects, history: history,
        ceiling: DBFS(value: -40))
}

private func past(_ night: Date, cued: Int, control: Int?) -> NightSummary {
    let plan = NightPlan(
        night: night,
        cued: [
            SubjectWeight(
                subjectID: subject(cued).id, signatureID: subject(cued).signatureID, weight: 1)
        ],
        uncuedControl: control.map { subject($0).id }, isAdaptationNight: false,
        controlSignature: SignatureID(rawValue: "control"), cueWindow: 900...10_800,
        cueInterval: 10, maxCueTime: 1_800, ceiling: DBFS(value: -40))
    let cue = CueEvent(
        time: evening, signatureID: SignatureID(rawValue: "s"), level: DBFS(value: -40), pDeep: 1)
    return NightSummary(
        plan: plan, lightsOut: evening, sleepOnset: nil, cues: [cue], stops: [], healthStages: [])
}

@Test func tenMinutesInManyPiecesAreNotLostToRounding() {
    let pieces = (0..<100).map { session(0, seconds: 6, at: evening + Double($0) * 7.3) }
    #expect(plan(pieces).cued.count == 1)
    #expect(plan(Array(pieces.dropLast())).cued.isEmpty)
}

@Test func equalStudyIsEqualWhateverItsOrderAndPieces() {
    // Subjects 1 and 2 both have 700.7 s, in different pieces. Subject 0 is the control.
    let sessions =
        [session(0, seconds: 700), session(2, seconds: 700.7, at: evening + 0.3)]
        + [500.1, 100.2, 100.4].map { session(1, seconds: $0, at: evening + $0) }
    for order in [sessions, sessions.reversed()] {
        let tonight = plan(order)
        #expect(tonight.uncuedControl == subject(0).id)
        #expect(tonight.cued.map(\.subjectID) == [subject(1).id, subject(2).id])
        #expect(tonight.cued.map(\.weight) == [0.5, 0.5])
    }
}

@Test func absurdlyLongSessionsStillGiveUsableWeights() {
    let tonight = plan((0..<3).map { session($0, seconds: 1e308) })
    #expect(tonight.cued.map(\.weight) == [0.5, 0.5])
}

@Test func aSubjectListedTwiceWithTwoSoundsKeepsOneOfThem() {
    let twice = [subject(0, sound: "b"), subject(0, sound: "a")]
    for subjects in [twice, twice.reversed()] {
        let tonight = plan([session(0, seconds: 900)], subjects: subjects)
        #expect(tonight.cued.map(\.signatureID.rawValue) == ["a"])
    }
}

@Test func aPastNightWithoutAUsableDateDoesNotCount() {
    let today = [session(0, seconds: 900), session(1, seconds: 900)]
    let usable = [past(evening - 86_400, cued: 1, control: 0)]
    #expect(plan(today, history: usable).uncuedControl == subject(1).id)
    for date in [Double.nan, .infinity, -.infinity] {
        let odd = past(Date(timeIntervalSinceReferenceDate: date), cued: 0, control: 1)
        #expect(plan(today, history: [odd] + usable).uncuedControl == subject(1).id)
        #expect(plan(today, history: usable + [odd]).uncuedControl == subject(1).id)
    }
}

@Test func onlyPastNightsWithoutAUsableDateMeanAdaptation() {
    let today = [session(0, seconds: 900)]
    #expect(plan(today, history: []).isAdaptationNight)
    for date in [Double.nan, .infinity, -.infinity] {
        let odd = past(Date(timeIntervalSinceReferenceDate: date), cued: 0, control: nil)
        #expect(plan(today, history: [odd]).isAdaptationNight)
    }
}

@Test func nightsOffAreRoundedToTheNearestDay() {
    for (hours, adapts) in [(7 * 24 + 11.0, false), (7 * 24 + 13, true)] {
        let last = past(evening - hours * 3_600, cued: 0, control: nil)
        #expect(plan([session(0, seconds: 900)], history: [last]).isAdaptationNight == adapts)
    }
}

@Test func aSubjectWithTheControlsSoundLeavesItsShareToTheRest() {
    let subjects = [
        subject(0, sound: "a"), subject(1, sound: "a"), subject(2, sound: "b"),
        subject(3, sound: "c"),
    ]
    let tonight = plan(
        [
            session(0, seconds: 900), session(1, seconds: 9_000), session(2, seconds: 900),
            session(3, seconds: 2_700),
        ], subjects: subjects, history: [past(evening - 86_400, cued: 0, control: nil)])
    #expect(tonight.uncuedControl == subject(0).id)
    #expect(tonight.cued.map(\.signatureID.rawValue) == ["c", "b"])
    #expect(tonight.cued.map(\.weight) == [0.75, 0.25])
}

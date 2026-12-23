import Foundation
import NightcueCore
import NightcuePolicy
import NightcueTestSupport
import Testing

// Task 3: an ordinary night. Every history here has a recent night with cues, so none is an adaptation night.

private let evening = Date(timeIntervalSince1970: 1_700_000_000.25)
private let day: TimeInterval = 86_400
private let controlSound = SignatureID(rawValue: "sig-control")

private func subject(_ number: Int) -> Subject {
    Subject(
        id: UUID(uuidString: "00000000-0000-0000-0000-00000000000\(number)") ?? UUID(),
        name: "Subject \(number)", signatureID: SignatureID(rawValue: "sig-0\(number)"),
        studyApps: [.paper], schedule: [])
}
private let subjects = (0..<5).map(subject)

private func session(_ number: Int?, minutes: Double?, at start: Date = evening - 7_200)
    -> StudySession
{
    StudySession(
        id: UUID(), app: .paper, subjectID: number.map { subject($0).id }, subjectConfirmed: true,
        mode: .alone, start: start, end: minutes.map { start + $0 * 60 })
}

/// A night in the past, `ago` days before the one being planned.
private func past(_ ago: Double, cued: [Int], control: Int?, cues: Int = 1) -> NightSummary {
    let night = evening - ago * day
    let plan = NightPlan(
        night: night,
        cued: cued.map {
            SubjectWeight(
                subjectID: subject($0).id, signatureID: subject($0).signatureID,
                weight: 1 / Double(cued.count))
        },
        uncuedControl: control.map { subject($0).id }, isAdaptationNight: false,
        controlSignature: controlSound, cueWindow: 900...10_800, cueInterval: 10,
        maxCueTime: 1_800, ceiling: DBFS(value: -40))
    return summary(plan, cues: cues)
}

private func summary(_ plan: NightPlan, cues: Int = 1) -> NightSummary {
    NightSummary(
        plan: plan, lightsOut: plan.night + 14_400, sleepOnset: plan.night + 15_600,
        cues: (0..<cues).map {
            CueEvent(
                time: plan.night + 17_000 + Double($0) * 10, signatureID: controlSound,
                level: DBFS(value: -40), pDeep: 1)
        }, stops: [], healthStages: [])
}

/// A recent night that says nothing about subjects 0 to 3.
private let recent = [past(1, cued: [4], control: nil)]

private func plan(
    _ sessions: [StudySession], history: [NightSummary] = recent, among: [Subject] = subjects,
    ceiling: Double = -40
) -> NightPlan {
    NightPlanner(controlSignature: controlSound).plan(
        night: evening, sessions: sessions, subjects: among, history: history,
        ceiling: DBFS(value: ceiling))
}

private func numbers(_ plan: NightPlan) -> [Int?] {
    plan.cued.map { cue in subjects.firstIndex { $0.id == cue.subjectID } }
}
private func control(_ plan: NightPlan) -> Int? {
    subjects.firstIndex { $0.id == plan.uncuedControl }
}

@Test func plannerPassesTheConformanceSuite() async {
    let violations = await NightPlanningConformance.run {
        NightPlanner(controlSignature: controlSound)
    }
    #expect(violations.isEmpty, "\(violations)")
}

@Test func anOrdinaryDayIsCuedWithTheDefaults() {
    let tonight = plan([session(0, minutes: 45)], ceiling: -52.5)
    #expect(numbers(tonight) == [0])
    #expect(tonight.cued.first?.signatureID.rawValue == "sig-00")
    #expect(tonight.cued.first?.weight == 1)
    #expect(tonight.uncuedControl == nil)
    #expect(!tonight.isAdaptationNight)
    #expect(tonight.night == evening)
    #expect(tonight.cueWindow == 900...10_800)
    #expect(tonight.cueInterval == 10)
    #expect(tonight.maxCueTime == 1_800)
    #expect(tonight.controlSignature == controlSound)
    #expect(tonight.ceiling.value == -52.5)
}

@Test func tenMinutesInTotalAreEnough() {
    let short = session(0, minutes: 9.9)
    #expect(numbers(plan([short])) == [])
    #expect(plan([short]).uncuedControl == nil)
    #expect(numbers(plan([session(0, minutes: 10)])) == [0])
    #expect(numbers(plan([session(0, minutes: 4), session(0, minutes: 6)])) == [0])
    // A subject below 10 minutes is neither cued nor the control.
    let both = plan([short, session(1, minutes: 30)])
    #expect(numbers(both) == [1])
    #expect(both.uncuedControl == nil)
}

@Test func sessionsWithoutAUsableLengthOrSubjectDoNotCount() {
    let odd = [
        session(0, minutes: nil), session(1, minutes: -60), session(nil, minutes: 60),
        session(2, minutes: .infinity), session(3, minutes: .nan), session(9, minutes: 60),
    ]
    #expect(numbers(plan(odd)) == [])
    #expect(plan(odd).uncuedControl == nil)
    // They don't spoil the usable sessions of the same subject either.
    let mixed = (0..<4).map { session($0, minutes: 30) }
    let tonight = plan(odd + mixed)
    #expect(tonight.cued.count == 3)
    #expect(tonight.cued.allSatisfy { abs($0.weight - 1.0 / 3) < 1e-9 })
}

@Test func theStudyDayIsNotCutAtMidnight() {
    let late = [
        session(0, minutes: 6, at: evening - 12 * 3_600),
        session(0, minutes: 6, at: evening + 7 * 3_600),
    ]
    #expect(numbers(plan(late)) == [0])
}

@Test func weightsFollowMinutesAndTheMostStudiedComesFirst() {
    let history = [past(1, cued: [0, 1, 2], control: nil), past(2, cued: [3], control: nil)]
    let tonight = plan(
        [
            session(1, minutes: 20), session(0, minutes: 30), session(2, minutes: 60),
            session(1, minutes: 10),
        ], history: history + [past(3, cued: [2], control: nil)])
    // Subject 2 has waited longest, so 0 and 1 share the night.
    #expect(control(tonight) == 2)
    #expect(numbers(tonight) == [0, 1])
    #expect(tonight.cued.allSatisfy { abs($0.weight - 0.5) < 1e-9 })

    let uneven = plan(
        [session(1, minutes: 60), session(0, minutes: 20), session(2, minutes: 40)],
        history: history + [past(3, cued: [2], control: nil)])
    #expect(numbers(uneven) == [1, 0])
    #expect(abs((uneven.cued.first?.weight ?? 0) - 0.75) < 1e-9)
}

@Test func theControlIsTheSubjectCuedOnTheMostNightsSinceItsLastTurn() {
    let today = [session(0, minutes: 30), session(1, minutes: 30), session(2, minutes: 30)]
    let history = [
        past(5, cued: [1, 2], control: 0), past(4, cued: [2], control: 1),
        past(3, cued: [1], control: nil), past(2, cued: [1], control: 2),
        past(1, cued: [1], control: nil),
    ]
    // Subject 0 had its turn longest ago, but only subject 1 was cued since its own.
    #expect(control(plan(today, history: history)) == 1)
    // The order of the history doesn't matter.
    #expect(control(plan(today, history: history.reversed())) == 1)
}

@Test func anEqualWaitGoesToTheOneWhoseTurnIsLongestAgo() {
    let today = [session(0, minutes: 30), session(1, minutes: 30)]
    let history = [
        past(6, cued: [0], control: 1), past(5, cued: [1], control: 0),
        past(4, cued: [0], control: nil),
    ]
    #expect(control(plan(today, history: history)) == 1)
    // A subject that never had its turn comes before one that did.
    let newer = [past(3, cued: [0], control: nil), past(2, cued: [1], control: nil)]
    #expect(control(plan(today, history: [past(9, cued: [4], control: 0)] + newer)) == 1)
}

@Test func nightsWithoutCuesAndTonightsOwnRecordDoNotCount() {
    let today = [session(0, minutes: 30), session(1, minutes: 30)]
    let base = [past(3, cued: [1], control: 0)]
    #expect(control(plan(today, history: base)) == 1)
    #expect(control(plan(today, history: base + [past(1, cued: [0], control: 1, cues: 0)])) == 1)
    #expect(control(plan(today, history: base + [past(0, cued: [0], control: 1)])) == 1)
    #expect(control(plan(today, history: base + [past(1, cued: [0], control: 1)])) == 0)
}

@Test func theOrderOfTheInputsChangesNothing() {
    let today = (0..<5).map { session($0, minutes: 30) }
    let expected = plan(today)
    #expect(expected.cued.count == 4)
    for shift in 1..<5 {
        func turned<T>(_ values: [T]) -> [T] { Array(values[shift...] + values[..<shift]) }
        let again = plan(turned(today), among: turned(subjects))
        #expect(numbers(again) == numbers(expected))
        #expect(again.uncuedControl == expected.uncuedControl)
    }
}

@Test func aSubjectListedTwiceDoesNoHarm() {
    let tonight = plan(
        [session(0, minutes: 30), session(1, minutes: 30)], among: subjects + subjects)
    #expect(tonight.cued.count == 1)
    #expect(tonight.uncuedControl != nil)
}

/// Plans night after night, each with the record of all nights before it.
private func turns(_ studied: [[Int]]) -> [(cued: [Int?], control: Int?)] {
    var history = [past(1, cued: [4], control: nil)]
    return studied.enumerated().map { index, today in
        let tonight = NightPlanner(controlSignature: controlSound).plan(
            night: evening + Double(index) * day,
            sessions: today.map { session($0, minutes: 30) }, subjects: subjects,
            history: history, ceiling: DBFS(value: -40))
        history.append(summary(tonight))
        return (numbers(tonight), control(tonight))
    }
}

@Test func subjectsTakeEqualTurnsAsTheControl() {
    for count in 2...4 {
        let nights = turns(Array(repeating: Array(0..<count), count: 12))
        for number in 0..<count {
            #expect(nights.filter { $0.control == number }.count == 12 / count)
        }
        // Nobody has two turns in a row, and nobody waits longer than one round.
        #expect(zip(nights, nights.dropFirst()).allSatisfy { $0.control != $1.control })
        #expect(Set(nights.prefix(count).map(\.control)).count == count)
    }
}

@Test func turnsStayEqualWhenSubjectsAreNotStudiedEveryDay() {
    // Subject 0 every day, 1 and 2 on alternate days.
    let nights = turns((0..<24).map { [0, 1 + $0 % 2] })
    for number in 0..<3 {
        #expect(nights.filter { $0.control == number }.count == 8)
    }
}

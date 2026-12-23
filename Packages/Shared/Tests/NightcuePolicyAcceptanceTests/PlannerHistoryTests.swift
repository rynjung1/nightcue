import Foundation
import NightcueCore
import NightcuePolicy
import Testing

// Task 4: adaptation nights, and subjects that share a sound.

private let controlSound = SignatureID(rawValue: "sig-control")
private let evening = Date(timeIntervalSince1970: 1_700_000_000.25)
private let day: TimeInterval = 86_400

private func subject(_ number: Int, sound: String) -> Subject {
    Subject(
        id: UUID(uuidString: "00000000-0000-0000-0000-00000000000\(number)") ?? UUID(),
        name: "Subject \(number)", signatureID: SignatureID(rawValue: sound),
        studyApps: [.paper], schedule: [])
}

/// Plans a night after 30 minutes of each subject.
private func plan(
    _ subjects: [Subject], on night: Date = evening, history: [NightSummary]
) -> NightPlan {
    let sessions = subjects.map {
        StudySession(
            id: UUID(), app: .paper, subjectID: $0.id, subjectConfirmed: true, mode: .alone,
            start: night - 7_200, end: night - 5_400)
    }
    return NightPlanner(controlSignature: controlSound).plan(
        night: night, sessions: sessions, subjects: subjects, history: history,
        ceiling: DBFS(value: -40))
}

private func summary(_ plan: NightPlan, cues: Int = 1) -> NightSummary {
    let cue = CueEvent(
        time: plan.night + 17_000, signatureID: controlSound, level: DBFS(value: -40), pDeep: 1)
    return NightSummary(
        plan: plan, lightsOut: plan.night + 14_400, sleepOnset: plan.night + 15_600,
        cues: Array(repeating: cue, count: cues), stops: [], healthStages: [])
}

private let maths = subject(0, sound: "sig-00")

/// A night on which only `maths` was cued.
private func past(_ night: Date, cues: Int = 1) -> NightSummary {
    var plan = plan([maths], on: night, history: [])
    plan.isAdaptationNight = false
    plan.cued = [SubjectWeight(subjectID: maths.id, signatureID: maths.signatureID, weight: 1)]
    return summary(plan, cues: cues)
}

private func expectAdaptation(_ plan: NightPlan) {
    #expect(plan.isAdaptationNight)
    #expect(plan.cued.isEmpty)
    #expect(plan.uncuedControl == nil)
    #expect(plan.controlSignature == controlSound)
    #expect(plan.cueWindow == 900...10_800)
    #expect(plan.cueInterval == 10)
    #expect(plan.maxCueTime == 1_800)
}

@Test func theFirstNightEverIsForAdaptation() {
    let two = [maths, subject(1, sound: "sig-01")]
    expectAdaptation(plan(two, history: []))
    // Also without any study, and when no earlier night had a cue.
    expectAdaptation(plan([], history: []))
    expectAdaptation(plan(two, history: [past(evening - day, cues: 0)]))
    // Tonight's own record is no history either.
    expectAdaptation(plan(two, history: [past(evening)]))
}

@Test func sevenNightsOffStartOver() {
    for (daysAgo, adapts) in [(1.0, false), (7, false), (8, true), (30, true)] {
        let tonight = plan([maths], history: [past(evening - daysAgo * day)])
        #expect(tonight.isAdaptationNight == adapts, "\(daysAgo) days ago")
        #expect(tonight.cued.isEmpty == adapts)
    }
    // The latest night with a cue counts, wherever it is in the history.
    let mixed = [past(evening - 2 * day), past(evening - 20 * day), past(evening - day, cues: 0)]
    #expect(!plan([maths], history: mixed).isAdaptationNight)
    #expect(!plan([maths], history: mixed.reversed()).isAdaptationNight)
}

@Test func oneAdaptationNightIsEnough() {
    let first = plan([maths], history: [])
    let second = plan([maths], on: evening + day, history: [summary(first)])
    #expect(!second.isAdaptationNight)
    #expect(second.cued.map(\.subjectID) == [maths.id])
    // An adaptation night without any cue is repeated.
    expectAdaptation(plan([maths], on: evening + day, history: [summary(first, cues: 0)]))
}

@Test func aRecordFromTheFutureDoesNotPreventAdaptation() {
    expectAdaptation(plan([maths], history: [past(evening + 3 * day)]))
}

@Test func aRecordFromTheFutureDoesNotDecideWhoseTurnItIs() {
    // The date was once set ahead by a year, on a night when subject 1 was cued and 0 was the control.
    let subjects = [maths, subject(1, sound: "sig-01")]
    var odd = plan(subjects, on: evening + 365 * day, history: [past(evening + 364 * day)])
    odd.uncuedControl = maths.id
    odd.cued = [
        SubjectWeight(
            subjectID: subjects[1].id, signatureID: subjects[1].signatureID, weight: 1)
    ]
    var history = [past(evening - day), summary(odd)]
    var controls: [Int?] = []
    for index in 0..<6 {
        let tonight = plan(subjects, on: evening + Double(index) * day, history: history)
        controls.append(subjects.firstIndex { $0.id == tonight.uncuedControl })
        history.append(summary(tonight))
    }
    #expect(controls == [0, 1, 0, 1, 0, 1])
}

@Test func nightsOffAreWholeDaysWhenTheClocksChange() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Toronto"))
    // The clocks go forward on 14 March 2027 and back on 7 November 2027.
    for (month, dayOfMonth) in [(3, 12), (11, 5)] {
        let last = try #require(
            calendar.date(
                from: DateComponents(year: 2027, month: month, day: dayOfMonth, hour: 18)))
        for (days, adapts) in [(7, false), (8, true)] {
            let night = try #require(calendar.date(byAdding: .day, value: days, to: last))
            #expect(night.timeIntervalSince(last) != Double(days) * day)
            let tonight = plan([maths], on: night, history: [past(last)])
            #expect(tonight.isAdaptationNight == adapts, "\(days) days from month \(month)")
        }
    }
}

@Test func aBreakDoesNotChangeWhoseTurnItIs() {
    let subjects = [maths, subject(1, sound: "sig-01")]
    var history = [past(evening - day)]
    // Three nights in a row, then 10 days later an adaptation night, then an ordinary one.
    let nights = [0.0, 1, 2, 12, 13].map { index in
        let tonight = plan(subjects, on: evening + index * day, history: history)
        history.append(summary(tonight))
        return tonight
    }
    #expect(nights.map(\.isAdaptationNight) == [false, false, false, true, false])
    #expect(nights.map(\.uncuedControl) == [0, 1, 0, nil, 1].map { $0.map { subjects[$0].id } })
}

@Test func theControlsSoundIsNeverCued() {
    // Subjects 0 and 1 share a sound.
    let subjects = [maths, subject(1, sound: "sig-00"), subject(2, sound: "sig-02")]
    var history = [past(evening - day)]
    var controls: [Int?] = []
    for index in 0..<12 {
        let tonight = plan(subjects, on: evening + Double(index) * day, history: history)
        let control = subjects.first { $0.id == tonight.uncuedControl }
        #expect(control != nil)
        #expect(!tonight.cued.isEmpty)
        #expect(!tonight.cued.contains { $0.signatureID == control?.signatureID })
        #expect(abs(tonight.cued.reduce(0) { $0 + $1.weight } - 1) < 1e-9)
        controls.append(subjects.firstIndex { $0.id == tonight.uncuedControl })
        history.append(summary(tonight))
    }
    // Everyone still gets turns, and both sounds are cued.
    #expect(Set(controls) == [0, 1, 2])
}

@Test func subjectsThatAllShareOneSoundAreCuedWithoutAControl() {
    let subjects = [maths, subject(1, sound: "sig-00")]
    let tonight = plan(subjects, history: [past(evening - day)])
    #expect(tonight.uncuedControl == nil)
    #expect(tonight.cued.map(\.subjectID) == subjects.map(\.id))
    #expect(tonight.cued.map(\.weight) == [0.5, 0.5])
}

@Test func planAndControllerAgreeOnWhatPlays() {
    let subjects = [maths, subject(1, sound: "sig-00"), subject(2, sound: "sig-02")]
    var first = NightRig(plan(subjects, history: []))
    first.sleep(from: 0, to: 3_000)
    #expect(first.cues.count == 180)
    #expect(Set(first.cues.map(\.sound)) == ["sig-control"])

    // It is subject 0's turn, so neither its sound nor subject 1 is cued.
    let tonight = plan(subjects, history: [past(evening - day)])
    #expect(tonight.uncuedControl == maths.id)
    var second = NightRig(tonight)
    second.sleep(from: 0, to: 3_000)
    #expect(second.cues.count == 180)
    #expect(Set(second.cues.map(\.sound)) == ["sig-02"])
}

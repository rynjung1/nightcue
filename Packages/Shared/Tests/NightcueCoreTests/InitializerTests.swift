import Foundation
import NightcueCore
import Testing

// The initializers are written by hand, so two swapped arguments of the same type would compile
// and survive a Codable round trip. Every value here is distinct to catch that.

private func date(_ seconds: TimeInterval) -> Date { Date(timeIntervalSince1970: seconds) }

@Test func studyTypesKeepEachArgument() {
    let slot = WeeklySlot(weekday: 1, startMinute: 2, endMinute: 3)
    #expect(slot.weekday == 1)
    #expect(slot.startMinute == 2)
    #expect(slot.endMinute == 3)

    let id = UUID()
    let subject = Subject(
        id: id, name: "MATH 239", signatureID: SignatureID(rawValue: "sig-03"),
        studyApps: [.paper], schedule: [slot])
    #expect(subject.id == id)
    #expect(subject.name == "MATH 239")
    #expect(subject.signatureID.rawValue == "sig-03")
    #expect(subject.studyApps == [.paper])
    #expect(subject.schedule == [slot])

    let sessionID = UUID()
    let session = StudySession(
        id: sessionID, app: .quizlet, subjectID: id, subjectConfirmed: true, mode: .alone,
        start: date(1), end: date(2), endConfirmed: true)
    #expect(session.id == sessionID)
    #expect(session.app == .quizlet)
    #expect(session.subjectID == id)
    #expect(session.subjectConfirmed)
    #expect(session.mode == .alone)
    #expect(session.start == date(1))
    #expect(session.end == date(2))
    #expect(session.endConfirmed)

    let score = SelfCheckScore(subjectID: id, date: date(3), score: 0.7)
    #expect(score.subjectID == id)
    #expect(score.date == date(3))
    #expect(score.score == 0.7)
}

@Test func soundAndSleepTypesKeepEachArgument() {
    let sample = MicLevelSample(time: date(1), rms: DBFS(value: -60), cuePlaying: true)
    #expect(sample.time == date(1))
    #expect(sample.rms.value == -60)
    #expect(sample.cuePlaying)

    let estimate = SleepEstimate(
        time: date(1), sleepOnset: date(2), pDeep: 0.4, stirring: true, signalOK: false)
    #expect(estimate.time == date(1))
    #expect(estimate.sleepOnset == date(2))
    #expect(estimate.pDeep == 0.4)
    #expect(estimate.stirring)
    #expect(!estimate.signalOK)

    let interval = SleepStageInterval(start: date(1), end: date(2), stage: .rem)
    #expect(interval.start == date(1))
    #expect(interval.end == date(2))
    #expect(interval.stage == .rem)
}

@Test func nightTypesKeepEachArgument() {
    let cuedID = UUID()
    let controlID = UUID()
    let signature = SignatureID(rawValue: "sig-01")
    let weight = SubjectWeight(subjectID: cuedID, signatureID: signature, weight: 0.6)
    #expect(weight.subjectID == cuedID)
    #expect(weight.signatureID == signature)
    #expect(weight.weight == 0.6)

    let plan = NightPlan(
        night: date(1), cued: [weight], uncuedControl: controlID, isAdaptationNight: true,
        controlSignature: SignatureID(rawValue: "sig-control"), cueWindow: 3...4, cueInterval: 5,
        maxCueTime: 6, ceiling: DBFS(value: -40))
    #expect(plan.night == date(1))
    #expect(plan.cued == [weight])
    #expect(plan.uncuedControl == controlID)
    #expect(plan.isAdaptationNight)
    #expect(plan.controlSignature.rawValue == "sig-control")
    #expect(plan.cueWindow == 3...4)
    #expect(plan.cueInterval == 5)
    #expect(plan.maxCueTime == 6)
    #expect(plan.ceiling.value == -40)

    let cue = CueEvent(
        time: date(7), signatureID: signature, level: DBFS(value: -45), pDeep: 0.9)
    #expect(cue.time == date(7))
    #expect(cue.signatureID == signature)
    #expect(cue.level.value == -45)
    #expect(cue.pDeep == 0.9)

    let summary = NightSummary(
        plan: plan, lightsOut: date(8), sleepOnset: date(9), cues: [cue], stops: [.userEnded],
        healthStages: [SleepStageInterval(start: date(10), end: date(11), stage: .core)])
    #expect(summary.plan.night == date(1))
    #expect(summary.lightsOut == date(8))
    #expect(summary.sleepOnset == date(9))
    #expect(summary.cues.map(\.time) == [date(7)])
    #expect(summary.stops == [.userEnded])
    #expect(summary.healthStages.map(\.start) == [date(10)])
}

import Foundation
import NightcueCore
import NightcuePolicy
import Testing

/// Why the coordinator may plan again at every start: tonight's own record changes nothing in the plan.
@Test func tonightsOwnRecordDoesNotChangeThePlan() throws {
    let planner = NightPlanner(controlSignature: SignatureID(rawValue: "control"))
    let day = Date(timeIntervalSince1970: 1_749_592_800)
    let subjects = (0..<3).map {
        Subject(
            id: UUID(), name: "\($0)", signatureID: SignatureID(rawValue: "sig-\($0)"),
            studyApps: [], schedule: [])
    }
    let sessions = subjects.enumerated().map { index, subject in
        StudySession(
            id: UUID(), app: .paper, subjectID: subject.id, subjectConfirmed: true, mode: .alone,
            start: day - 7_200, end: day - 7_200 + 1_200 * Double(index + 1), endConfirmed: true)
    }
    func plan(_ history: [NightSummary]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(
            planner.plan(
                night: day, sessions: sessions, subjects: subjects, history: history,
                ceiling: DBFS(value: -40)))
    }
    func night(_ date: Date, after history: [NightSummary]) -> NightSummary {
        let plan = planner.plan(
            night: date, sessions: sessions, subjects: subjects, history: history,
            ceiling: DBFS(value: -40))
        let cue = CueEvent(
            time: date, signatureID: subjects[0].signatureID, level: DBFS(value: -50), pDeep: 0.9)
        return NightSummary(
            plan: plan, lightsOut: date, sleepOnset: nil, cues: [cue], stops: [], healthStages: [])
    }
    let before = night(day - 86_400, after: [])
    let tonight = night(day, after: [before])
    #expect(tonight.plan.uncuedControl != nil && !tonight.plan.cued.isEmpty)
    #expect(try plan([before]) == plan([before, tonight]))
    #expect(try plan([]) == plan([night(day, after: [])]))
}

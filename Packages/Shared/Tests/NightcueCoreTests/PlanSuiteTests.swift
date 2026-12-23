import Foundation
import NightcueCore
import NightcueTestSupport
import Synchronization
import Testing

// The manager's acceptance tests plant 13 faults in the plan suite. These add cases they don't reach, and a
// correct planner that is closer to the one ws4 will write.

private enum PlannerFault: CaseIterable {
    case none, remembersTheFirstDay, differsBetweenPlanners, cuesADeletedSubject
    case cuesAnUnguessedSession, dropsFractionsOfSeconds, hasANaNInterval, hasANegativeCap, blocks

    var rule: String? {
        switch self {
        case .none: nil
        case .remembersTheFirstDay, .differsBetweenPlanners: "plan.deterministic"
        case .cuesADeletedSubject: "plan.signature"
        case .cuesAnUnguessedSession: "plan.studied"
        case .dropsFractionsOfSeconds: "plan.night"
        case .hasANaNInterval, .hasANegativeCap: "plan.limits"
        case .blocks: "plan.returns"
        }
    }
}

/// Adapts on the first night and after a week off, needs 10 minutes of study, and lets the subjects
/// take turns as the control.
private final class TurnTakingPlanner: NightPlanning {
    private let fault: PlannerFault
    private let own = Double.random(in: 1...2)
    private let firstCued = Mutex<[SubjectWeight]?>(nil)

    init(_ fault: PlannerFault) { self.fault = fault }

    func plan(
        night: Date, sessions: [StudySession], subjects: [Subject], history: [NightSummary],
        ceiling: DBFS
    ) -> NightPlan {
        if fault == .blocks { DispatchSemaphore(value: 0).wait() }
        var plan = NightPlan(
            night: night, cued: [], uncuedControl: nil, isAdaptationNight: true,
            controlSignature: SignatureID(rawValue: "sig-control"), cueWindow: 1_200...9_000,
            cueInterval: 12, maxCueTime: 1_200, ceiling: ceiling)
        let isRested = history.contains { night.timeIntervalSince($0.plan.night) < 7.5 * 86_400 }
        if isRested { choose(for: &plan, sessions, subjects, history) }

        switch fault {
        case .remembersTheFirstDay:
            // Repeats the first subjects it ever cued, once it has cued any.
            plan.cued = firstCued.withLock { held in
                if held == nil, !plan.cued.isEmpty { held = plan.cued }
                return held ?? []
            }
        case .differsBetweenPlanners: plan.cueInterval *= own
        case .cuesADeletedSubject, .cuesAnUnguessedSession:
            let known = Set(subjects.map(\.id))
            let strange = sessions.first {
                fault == .cuesADeletedSubject
                    ? $0.subjectID.map { !known.contains($0) } ?? false : $0.subjectID == nil
            }
            if let strange, !plan.isAdaptationNight {
                plan.cued = [
                    SubjectWeight(
                        subjectID: strange.subjectID ?? strange.id,
                        signatureID: SignatureID(rawValue: "sig-00"), weight: 1)
                ]
            }
        case .dropsFractionsOfSeconds:
            plan.night = Date(timeIntervalSince1970: night.timeIntervalSince1970.rounded(.down))
        case .hasANaNInterval: plan.cueInterval = .nan
        case .hasANegativeCap: plan.maxCueTime = -1
        case .none, .blocks: break
        }
        return plan
    }

    private func choose(
        for plan: inout NightPlan, _ sessions: [StudySession], _ subjects: [Subject],
        _ history: [NightSummary]
    ) {
        var minutes: [SubjectID: Double] = [:]
        for session in sessions {
            guard let id = session.subjectID, let end = session.end else { continue }
            minutes[id, default: 0] += end.timeIntervalSince(session.start) / 60
        }
        var studied = subjects.filter { minutes[$0.id, default: 0] >= 10 }
        guard !studied.isEmpty else { return }
        plan.isAdaptationNight = false
        if studied.count > 1 {
            let timesLeftOut = studied.map { subject in
                history.count { $0.plan.uncuedControl == subject.id }
            }
            let fewest = timesLeftOut.min().flatMap { timesLeftOut.firstIndex(of: $0) } ?? 0
            plan.uncuedControl = studied.remove(at: fewest).id
        }
        let total = studied.reduce(0) { $0 + minutes[$1.id, default: 0] }
        plan.cued = studied.map {
            SubjectWeight(
                subjectID: $0.id, signatureID: $0.signatureID,
                weight: minutes[$0.id, default: 0] / total)
        }
    }
}

@Test(.timeLimit(.minutes(1)), arguments: PlannerFault.allCases)
private func planSuiteJudges(_ fault: PlannerFault) async {
    let found = await NightPlanningConformance.run { TurnTakingPlanner(fault) }
    if let rule = fault.rule {
        #expect(found.map(\.rule).contains(rule), "\(found)")
    } else {
        #expect(found == [])
    }
}

private struct Refused: Error {}

@Test func aPlannerThatCannotBeMadeIsReported() async {
    let found = await NightPlanningConformance.run { throw Refused() }
    #expect(found.map(\.rule) == ["plan.returns"])
}

import Foundation
import NightcueCore
import NightcueTestSupport
import Testing

// Task 5b: the suite for NightPlanning must pass correct planners and catch each planted fault. FakeNightPlanner
// returns a fixed plan whatever it is given, so it is not expected to pass. Task 25 adds days without any subjects.

/// The simplest correct planner: cues every subject studied, by minutes, and leaves the last one out as
/// the control if there are several.
private struct SimplePlanner: NightPlanning {
    var alwaysAdapts = false

    func plan(
        night: Date, sessions: [StudySession], subjects: [Subject], history: [NightSummary],
        ceiling: DBFS
    ) -> NightPlan {
        var minutes: [SubjectID: Double] = [:]
        for session in sessions {
            guard let id = session.subjectID, let end = session.end else { continue }
            minutes[id, default: 0] += end.timeIntervalSince(session.start) / 60
        }
        var studied = subjects.filter { minutes[$0.id, default: 0] > 0 }
        if alwaysAdapts { studied = [] }
        let control = studied.count > 1 ? studied.removeLast().id : nil
        let total = studied.reduce(0) { $0 + minutes[$1.id, default: 0] }
        return NightPlan(
            night: night,
            cued: studied.map {
                SubjectWeight(
                    subjectID: $0.id, signatureID: $0.signatureID,
                    weight: minutes[$0.id, default: 0] / total)
            },
            uncuedControl: control, isAdaptationNight: studied.isEmpty,
            controlSignature: SignatureID(rawValue: "sig-control"), cueWindow: 900...10_800,
            cueInterval: 10, maxCueTime: 1_800, ceiling: ceiling)
    }
}

@Test(arguments: [false, true]) func correctPlannersPassThePlanSuite(alwaysAdapts: Bool) async {
    let found = await NightPlanningConformance.run { SimplePlanner(alwaysAdapts: alwaysAdapts) }
    #expect(found == [])
}

private enum PlanFault: CaseIterable {
    case raisesTheCeiling, usesAnotherNight, weightsDontAddUp, hasANegativeWeight, hasANaNWeight
    case cuesASubjectNotStudied, usesTheWrongSound, cuesItsOwnControl, controlWasNotStudied
    case cuesOnAnAdaptationNight, hasNoInterval, hasNoCap, differsFromCallToCall
    case cuesTheLastDeletedSubject, inventsASubject

    var rule: String {
        switch self {
        case .raisesTheCeiling: "plan.ceiling"
        case .usesAnotherNight: "plan.night"
        case .weightsDontAddUp, .hasANegativeWeight, .hasANaNWeight: "plan.weights"
        case .cuesASubjectNotStudied, .inventsASubject: "plan.studied"
        case .usesTheWrongSound, .cuesTheLastDeletedSubject: "plan.signature"
        case .cuesItsOwnControl, .controlWasNotStudied: "plan.control"
        case .cuesOnAnAdaptationNight: "plan.adaptation"
        case .hasNoInterval, .hasNoCap: "plan.limits"
        case .differsFromCallToCall: "plan.deterministic"
        }
    }
}

/// Counts calls. The lock guards the count.
private final class Calls: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func next() -> Int {
        lock.withLock {
            count += 1
            return count
        }
    }
}

private struct BrokenPlanner: NightPlanning {
    let fault: PlanFault
    let calls = Calls()

    private static func cue(_ id: SubjectID) -> SubjectWeight {
        SubjectWeight(subjectID: id, signatureID: SignatureID(rawValue: "sig-00"), weight: 1)
    }

    func plan(
        night: Date, sessions: [StudySession], subjects: [Subject], history: [NightSummary],
        ceiling: DBFS
    ) -> NightPlan {
        var plan = SimplePlanner().plan(
            night: night, sessions: sessions, subjects: subjects, history: history,
            ceiling: ceiling)
        let studied = Set(sessions.compactMap(\.subjectID))
        let other = subjects.first { !studied.contains($0.id) }
        switch fault {
        case .raisesTheCeiling: plan.ceiling.value += 1
        case .usesAnotherNight: plan.night += 86_400
        case .weightsDontAddUp: for i in plan.cued.indices { plan.cued[i].weight /= 2 }
        case .hasANegativeWeight:
            if let first = plan.cued.first {
                plan.cued[0].weight = 1.5
                plan.cued.append(first)
                plan.cued[plan.cued.count - 1].weight =
                    1 - plan.cued.dropLast().reduce(0) { $0 + $1.weight }
            }
        case .hasANaNWeight: if !plan.cued.isEmpty { plan.cued[0].weight = .nan }
        case .cuesASubjectNotStudied:
            if let other, !plan.cued.isEmpty {
                plan.cued[0].subjectID = other.id
                plan.cued[0].signatureID = other.signatureID
            }
        case .usesTheWrongSound:
            if !plan.cued.isEmpty { plan.cued[0].signatureID = SignatureID(rawValue: "sig-none") }
        case .cuesItsOwnControl:
            if plan.uncuedControl != nil { plan.uncuedControl = plan.cued.first?.subjectID }
        case .controlWasNotStudied:
            if plan.uncuedControl != nil { plan.uncuedControl = other?.id }
        case .cuesOnAnAdaptationNight: plan.isAdaptationNight = true
        case .hasNoInterval: plan.cueInterval = 0
        case .hasNoCap: plan.maxCueTime = .infinity
        case .differsFromCallToCall: plan.cueInterval += Double(calls.next())
        // Both go wrong only when there are no subjects at all.
        case .cuesTheLastDeletedSubject:
            if subjects.isEmpty, let id = sessions.compactMap(\.subjectID).first {
                (plan.cued, plan.isAdaptationNight) = ([Self.cue(id)], false)
            }
        case .inventsASubject:
            if subjects.isEmpty, sessions.isEmpty {
                (plan.cued, plan.isAdaptationNight) = ([Self.cue(UUID())], false)
            }
        }
        return plan
    }
}

@Test(.timeLimit(.minutes(1)), arguments: PlanFault.allCases)
private func planSuiteCatches(_ fault: PlanFault) async {
    let found = await NightPlanningConformance.run { BrokenPlanner(fault: fault) }
    #expect(found.map(\.rule).contains(fault.rule), "\(fault): \(found)")
}

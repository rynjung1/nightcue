#if DEBUG

import Foundation
import NightcueCore

/// Checks that a ``NightPlanning`` follows docs/CONTRACTS.md.
///
/// It asks for a plan for a number of made-up days. What the contract leaves open is not checked: when
/// to adapt, how much study counts, which subject is the control, and the values of the cue window, the
/// interval and the cap. A planner that makes every night an adaptation night therefore passes, but
/// then the rules about cued subjects prove nothing.
public enum NightPlanningConformance {
    /// Returns every rule the planner breaks; empty if it conforms. A planner that can't be made, or
    /// doesn't answer in time, is reported as `plan.returns`.
    ///
    /// - Parameter make: Returns a new planner each time it is called.
    public static func run(
        _ make: @escaping @Sendable () async throws -> any NightPlanning
    ) async -> [Violation] {
        let report = Report()
        let rule = "plan.returns"
        await report.group(rule, make) { planner in
            var first: [NightPlan] = []
            for day in MadeUpDay.all {
                let plan = try await plan(day, by: planner, rule, report)
                check(plan, for: day, report)
                first.append(plan)
            }
            // The same planner again, after it has seen all the other days, and then a new one.
            let other = try await report.run(
                rule, "making a second planner", limit: Report.makeTimeLimit, make)
            for (day, expected) in zip(MadeUpDay.all, first) {
                for (which, planner) in [("the same planner", planner), ("a new planner", other)] {
                    let again = try await plan(day, by: planner, rule, report)
                    // Compared as text, so that NaN equals NaN. Dates lose their fractions there, but
                    // `plan.night` checks the only date exactly.
                    if "\(again)" != "\(expected)" {
                        report.fail(
                            "plan.deterministic",
                            "\(day.name): expected the same plan from \(which), "
                                + "but got \(again) after \(expected)")
                    }
                }
            }
        }
        return report.violations
    }

    private static func plan(
        _ day: MadeUpDay, by planner: any NightPlanning, _ rule: String, _ report: Report
    ) async throws -> NightPlan {
        try await report.run(rule, "planning \(day.name)") {
            planner.plan(
                night: day.night, sessions: day.sessions, subjects: day.subjects,
                history: day.history, ceiling: day.ceiling)
        }
    }

    private static func check(_ plan: NightPlan, for day: MadeUpDay, _ report: Report) {
        func expect(_ rule: String, _ what: String, _ holds: Bool, _ expected: String, got: Any) {
            report.expect(rule, "\(day.name): \(what)", holds, expected, got: got)
        }
        expect(
            "plan.night", "the night", plan.night == day.night, "\(day.night) exactly",
            got: plan.night)
        expect(
            "plan.ceiling", "the ceiling", plan.ceiling == day.ceiling, "\(day.ceiling.value)",
            got: plan.ceiling.value)

        let weights = plan.cued.map(\.weight)
        expect(
            "plan.weights", "the weights", weights.allSatisfy { $0.isFinite && $0 >= 0 },
            "finite numbers of at least 0", got: weights)
        // Written so that NaN is reported. The slack is for rounding.
        expect(
            "plan.weights", "the sum of the weights",
            weights.isEmpty || abs(weights.reduce(0, +) - 1) <= 1e-6, "1", got: weights)

        let studied = Set(day.sessions.compactMap(\.subjectID))
        let cued = Set(plan.cued.map(\.subjectID))
        expect(
            "plan.studied", "the cued subjects", cued.isSubset(of: studied),
            "only subjects studied that day", got: day.names(cued))
        for cue in plan.cued {
            let own = day.subjects.first { $0.id == cue.subjectID }?.signatureID
            expect(
                "plan.signature", "the sound for \(day.names([cue.subjectID]))",
                cue.signatureID == own, own?.rawValue ?? "no cue, as the subject was deleted",
                got: cue.signatureID.rawValue)
        }
        if let control = plan.uncuedControl {
            expect(
                "plan.control", "the uncued control",
                studied.contains(control) && !cued.contains(control),
                "a subject studied that day and not cued", got: day.names([control]))
        }
        expect(
            "plan.adaptation", "the cued subjects on an adaptation night",
            !plan.isAdaptationNight || plan.cued.isEmpty, "none", got: day.names(cued))
        expect(
            "plan.limits", "cueInterval", plan.cueInterval.isFinite && plan.cueInterval > 0,
            "a finite number above 0", got: plan.cueInterval)
        expect(
            "plan.limits", "maxCueTime", plan.maxCueTime.isFinite && plan.maxCueTime >= 0,
            "a finite number of at least 0", got: plan.maxCueTime)
    }
}

/// Everything a planner is given for one night.
private struct MadeUpDay: Sendable {
    let name: String
    let sessions: [StudySession]
    let history: [NightSummary]
    let ceiling: DBFS
    let subjects: [Subject]
    let night = evening

    func names(_ ids: Set<SubjectID>) -> [String] {
        ids.map { id in subjects.first { $0.id == id }?.name ?? "an unknown subject" }.sorted()
    }

    /// Creates a day from what was studied: the number of a subject, nil if it was never guessed, and
    /// minutes, nil if the session is still running.
    init(
        _ name: String, _ studied: [(subject: Int?, minutes: Double?)],
        subjects: [Subject] = allSubjects, history: [NightSummary] = recentNights,
        ceiling: Double = -40
    ) {
        self.name = name
        self.subjects = subjects
        self.history = history
        self.ceiling = DBFS(value: ceiling)
        // The sessions begin an hour apart, from 9:00.
        sessions = studied.enumerated().map { index, session in
            let start = evening - (9 - Double(index)) * 3_600
            return StudySession(
                id: UUID(), app: StudyApp.allCases[index % StudyApp.allCases.count],
                subjectID: session.subject.map {
                    allSubjects.indices.contains($0) ? allSubjects[$0].id : deletedSubject
                },
                subjectConfirmed: index.isMultiple(of: 2), mode: index == 1 ? .overMusic : .alone,
                start: start, end: session.minutes.map { start + $0 * 60 },
                endConfirmed: session.minutes != nil)
        }
    }

    // Subject 4 is never studied, and subject 9 has been deleted.
    static let all = [
        MadeUpDay("a day without study", []),
        MadeUpDay("a day with one subject", [(0, 50)]),
        MadeUpDay("a day with two subjects", [(1, 30), (0, 45)], ceiling: -52.25),
        MadeUpDay(
            "a day with four subjects, some studied twice",
            [(2, 35), (0, 25), (3, 50), (1, 55), (0, 40), (2, 30)], ceiling: 0),
        MadeUpDay("a day with three equal subjects", [(3, 30), (1, 30), (2, 30)], ceiling: -160),
        MadeUpDay(
            "a day with sessions that have no subject, or a deleted one",
            [(nil, 45), (0, 30), (9, 50), (1, 40)]),
        MadeUpDay("a day with only a session that has no subject", [(nil, 45)]),
        MadeUpDay("a day without any subjects", [], subjects: []),
        // The past nights cued it.
        MadeUpDay("a day with study, but its only subject was deleted", [(0, 45)], subjects: []),
        MadeUpDay("a day with very short and unfinished study", [(0, 0), (1, 1), (2, nil)]),
        MadeUpDay("the first night ever", [(0, 45), (1, 30)], history: []),
        MadeUpDay("a night after two weeks off", [(0, 45), (1, 30)], history: oldNights),
    ]
}

/// 18:00 local time, a quarter of a second past, so that a planner which drops fractions is caught.
private let evening =
    Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_700_000_000)) + 18 * 3_600 + 0.25

private let deletedSubject = UUID()

private let allSubjects = (0..<5).map { number in
    Subject(
        id: UUID(), name: "Subject \(number)", signatureID: SignatureID(rawValue: "sig-0\(number)"),
        studyApps: [.paper], schedule: [])
}

/// The last five nights: one to adapt, then two subjects taking turns as the control.
private let recentNights = (0..<5).map { index in pastNight(daysAgo: 5 - index, index) }
private let oldNights = (0..<5).map { index in pastNight(daysAgo: 19 - index, index) }

private func pastNight(daysAgo: Int, _ index: Int) -> NightSummary {
    let isAdaptationNight = index == 0
    let (cued, control) = (allSubjects[index % 2], allSubjects[(index + 1) % 2])
    let night = evening - Double(daysAgo) * 86_400
    let plan = NightPlan(
        night: night,
        cued: isAdaptationNight
            ? [] : [SubjectWeight(subjectID: cued.id, signatureID: cued.signatureID, weight: 1)],
        uncuedControl: isAdaptationNight ? nil : control.id, isAdaptationNight: isAdaptationNight,
        controlSignature: SignatureID(rawValue: "sig-control"), cueWindow: 900...10_800,
        cueInterval: 10, maxCueTime: 1_800, ceiling: DBFS(value: -45))
    let lightsOut = night + 5 * 3_600
    let sound = isAdaptationNight ? plan.controlSignature : cued.signatureID
    return NightSummary(
        plan: plan, lightsOut: lightsOut, sleepOnset: lightsOut + 1_200,
        cues: [
            CueEvent(
                time: lightsOut + 2_700, signatureID: sound, level: DBFS(value: -45), pDeep: 0.95)
        ],
        stops: [.windowEnded], healthStages: [])
}

#endif

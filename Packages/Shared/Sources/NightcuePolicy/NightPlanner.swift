import Foundation
import NightcueCore

/// Decides what to play tonight from what was studied today and how earlier nights went.
///
/// Subjects with at least 10 minutes of study share the night by study time. If there are two or
/// more, one of them stays uncued as the control, and they take turns at that.
///
/// It is a pure function of its input, and the order of the sessions, subjects and history doesn't
/// matter.
public struct NightPlanner: NightPlanning {
    /// A subject studied long enough today to be cued.
    private struct Candidate {
        let id: SubjectID
        let signature: SignatureID
        let milliseconds: Double
        /// Breaks every tie, so that no order depends on a `Dictionary`.
        var name: String { id.uuidString }
    }

    /// The least study a subject needs in a day, in milliseconds.
    private static let leastStudy = 600_000.0
    /// The most one session counts for, in seconds: 31 years. It only keeps sums finite and exact
    /// when a date is wrong.
    private static let longestSession: TimeInterval = 1e9

    private let controlSignature: SignatureID

    /// Creates a planner. `controlSignature` is the meaningless sound for adaptation nights.
    public init(controlSignature: SignatureID) {
        self.controlSignature = controlSignature
    }

    /// Plans one night. All of `sessions` count as today's, whatever their dates. A record in
    /// `history` of the same night is tonight's own, and is left out.
    public func plan(
        night: Date, sessions: [StudySession], subjects: [Subject],
        history: [NightSummary], ceiling: DBFS
    ) -> NightPlan {
        let candidates = Self.candidates(sessions, subjects)
        let pastNights = history.filter {
            !$0.cues.isEmpty && $0.plan.night != night
                && $0.plan.night.timeIntervalSinceReferenceDate.isFinite
        }
        let control = Self.control(among: candidates, after: pastNights)
        return NightPlan(
            night: night, cued: Self.weights(of: candidates.filter { $0.id != control }),
            uncuedControl: control, isAdaptationNight: false, controlSignature: controlSignature,
            cueWindow: 900...10_800, cueInterval: 10, maxCueTime: 1_800, ceiling: ceiling)
    }

    /// The subjects with enough study, in no particular order.
    private static func candidates(_ sessions: [StudySession], _ subjects: [Subject]) -> [Candidate]
    {
        // Whole milliseconds add up exactly, so neither the order of the sessions nor the rounding
        // of dates can change who qualifies.
        var studied: [SubjectID: Double] = [:]
        for session in sessions {
            guard let id = session.subjectID, let end = session.end else { continue }
            let length = end.timeIntervalSince(session.start)
            guard length.isFinite, length > 0 else { continue }
            studied[id, default: 0] += (min(length, longestSession) * 1_000).rounded()
        }
        // A subject listed twice gets the same sound whichever comes first.
        let signatures = Dictionary(subjects.map { ($0.id, $0.signatureID) }) {
            $0.rawValue <= $1.rawValue ? $0 : $1
        }
        return studied.compactMap { id, milliseconds in
            guard milliseconds >= leastStudy, let signature = signatures[id] else { return nil }
            return Candidate(id: id, signature: signature, milliseconds: milliseconds)
        }
    }

    /// Whose turn it is to stay uncued: the subject cued on the most nights since it last was the
    /// control, then the one whose turn is longest ago. Nil if fewer than two subjects qualify.
    private static func control(
        among candidates: [Candidate], after nights: [NightSummary]
    ) -> SubjectID? {
        guard candidates.count > 1 else { return nil }
        let waits = candidates.map { candidate in
            let lastTurn =
                nights.filter { $0.plan.uncuedControl == candidate.id }.map(\.plan.night).max()
                ?? Date(timeIntervalSinceReferenceDate: -.infinity)
            let cuedSince = nights.filter { night in
                night.plan.night > lastTurn
                    && night.plan.cued.contains { $0.subjectID == candidate.id }
            }.count
            return (candidate: candidate, cuedSince: cuedSince, lastTurn: lastTurn)
        }
        return waits.min {
            (-$0.cuedSince, $0.lastTurn, $0.candidate.name)
                < (-$1.cuedSince, $1.lastTurn, $1.candidate.name)
        }?.candidate.id
    }

    /// Shares the night by study time, most studied first.
    private static func weights(of candidates: [Candidate]) -> [SubjectWeight] {
        let total = candidates.reduce(0) { $0 + $1.milliseconds }
        return candidates.sorted { (-$0.milliseconds, $0.name) < (-$1.milliseconds, $1.name) }
            .map {
                SubjectWeight(
                    subjectID: $0.id, signatureID: $0.signature, weight: $0.milliseconds / total)
            }
    }
}

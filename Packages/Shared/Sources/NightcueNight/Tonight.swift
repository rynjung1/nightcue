import Foundation
import NightcueCore

/// What a start gives the night: its plan, and the record that goes on.
struct Tonight {
    let plan: NightPlan
    let record: NightSummary

    /// Plans from the data as it is now, at every start: the same data gives the same plan.
    ///
    /// - Parameter cueTimeLimit: The user's setting. It only ever lowers the plan's cue time, and one that is
    ///   no number allows no cues.
    init(
        _ reading: StudyData.Reading, planner: any NightPlanning, ceiling: DBFS,
        cueTimeLimit: TimeInterval
    ) {
        var plan = planner.plan(
            night: reading.sleep.night, sessions: reading.sessions, subjects: reading.subjects,
            history: reading.history, ceiling: ceiling)
        plan.maxCueTime = Self.cueTimeLeft(
            of: plan.maxCueTime, limit: cueTimeLimit, record: reading.record)

        var record =
            reading.record
            ?? NightSummary(
                plan: plan, lightsOut: reading.time, sleepOnset: nil, cues: [], stops: [],
                healthStages: [])
        // The night goes on, so its earlier end is none.
        record.stops.removeAll { $0 == .userEnded }

        self.plan = plan
        self.record = record
    }

    /// What is left of the cue time after the cues that this night's record already has.
    private static func cueTimeLeft(
        of planned: TimeInterval, limit: TimeInterval, record: NightSummary?
    ) -> TimeInterval {
        let used = record.map { Double($0.cues.count) * $0.plan.cueInterval } ?? 0
        // In doubt none: `>=` is false for a value that is no number.
        guard limit >= 0, used >= 0 else { return 0 }
        let allowed = planned <= limit ? planned : limit
        return max(allowed - used, 0)
    }
}

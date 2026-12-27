import Foundation
import NightcueCore

/// What a start gives the night: its plan, and the record that goes on.
struct Tonight {
    /// When the night starts.
    let lightsOut: Date
    /// With the cue time that is left for this night.
    let plan: NightPlan
    let record: NightRecord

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
        // In doubt none: `>=` is false for a value that is no number.
        let limit = cueTimeLimit >= 0 && !reading.isCueTimeLost ? cueTimeLimit : 0
        plan.maxCueTime = plan.maxCueTime <= limit ? max(plan.maxCueTime, 0) : limit
        lightsOut = reading.time
        record = NightRecord(
            continuing: reading.record, plan: plan, subjects: reading.subjects,
            sleepStart: reading.sleep.start, time: reading.time)

        // What the cues that this record already has have left.
        let used = reading.record.map { Double($0.cues.count) * $0.plan.cueInterval } ?? 0
        plan.maxCueTime = used >= 0 ? max(plan.maxCueTime - used, 0) : 0
        self.plan = plan
    }
}

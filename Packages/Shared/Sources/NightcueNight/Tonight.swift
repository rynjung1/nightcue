import Foundation
import NightcueCore

/// What a start gives the night: its plan, the record that goes on, and what to remember of the sleep.
struct Tonight {
    let plan: NightPlan
    let record: NightSummary
    let sleep: SleepStart

    /// The contract's default, for a sleep that is only known from its record.
    private static let defaultCueTime: TimeInterval = 1_800

    /// - Parameter cueTimeLimit: The user's setting. It only ever lowers the plan's cue time, and one that is
    ///   no number allows no cues.
    init(
        _ reading: StudyData.Reading, planner: any NightPlanning, ceiling: DBFS,
        cueTimeLimit: TimeInterval
    ) {
        var sleep: SleepStart
        var plan: NightPlan
        if let kept = Self.keptPlan(reading) {
            plan = kept
            plan.ceiling = ceiling
            sleep =
                reading.sleep?.remembered
                ?? SleepStart(
                    night: reading.night, start: reading.start,
                    sessions: Set(reading.sessions.map(\.id)),
                    plannedCueTime: Self.defaultCueTime, cuesBefore: 0)
        } else {
            plan = planner.plan(
                night: reading.night, sessions: reading.sessions, subjects: reading.subjects,
                history: reading.history, ceiling: ceiling)
            sleep = SleepStart(
                night: reading.night, start: reading.start,
                sessions: Set(reading.sessions.map(\.id)), plannedCueTime: plan.maxCueTime,
                cuesBefore: reading.record?.cues.count ?? 0)
        }
        plan.maxCueTime = Self.cueTimeLeft(
            of: sleep.plannedCueTime, limit: cueTimeLimit, record: reading.record)

        var record =
            reading.record
            ?? NightSummary(
                plan: plan, lightsOut: reading.time, sleepOnset: nil, cues: [], stops: [],
                healthStages: [])
        // The night goes on, so its earlier end is none.
        record.stops.removeAll { $0 == .userEnded }

        self.plan = plan
        self.record = record
        self.sleep = sleep
    }

    /// The plan of the same sleep, if it has played a cue and nothing was studied since it was made.
    private static func keptPlan(_ reading: StudyData.Reading) -> NightPlan? {
        guard let sleep = reading.sleep, let record = reading.record else { return nil }
        let isUsed: Bool
        let isAdded: (StudySession) -> Bool
        if let remembered = sleep.remembered {
            isUsed = record.cues.count > remembered.cuesBefore
            isAdded = { !remembered.sessions.contains($0.id) }
        } else {
            isUsed = !record.cues.isEmpty
            isAdded = { $0.end.map { $0 > record.lightsOut } ?? false }
        }
        return isUsed && !reading.sessions.contains(where: isAdded) ? record.plan : nil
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

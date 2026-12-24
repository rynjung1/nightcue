import Foundation
import NightcueCore

/// What the ``NightCoordinator`` reads before a night, and where it saves the night's record.
public struct StudyData: Sendable {
    let settle: @Sendable () async throws -> Void
    private let usableSessions: @Sendable (Date, Date) async throws -> [StudySession]
    private let subjects: any SubjectStore
    let nights: any NightLogStore

    /// Creates the way to the data. Reads nothing.
    ///
    /// - Parameters:
    ///   - settle: Finishes a study session that still runs. Called with the study sound refused.
    ///   - usableSessions: Returns the sessions that start from the first date on and before the second one.
    ///   - subjects: Every subject.
    ///   - nights: The records of the nights. The coordinator reads the earlier ones and saves tonight's.
    public init(
        settle: @escaping @Sendable () async throws -> Void,
        usableSessions:
            @escaping @Sendable (_ from: Date, _ to: Date) async throws -> [StudySession],
        subjects: any SubjectStore, nights: any NightLogStore
    ) {
        self.settle = settle
        self.usableSessions = usableSessions
        self.subjects = subjects
        self.nights = nights
    }

    /// Everything that tonight is planned from.
    struct Reading {
        /// When this start is.
        var time: Date
        /// The sleep that this start belongs to: the last one that goes on, or a new one.
        var sleep: SleepStart
        /// The usable sessions of the study day that the sleep belongs to.
        var sessions: [StudySession]
        var subjects: [Subject]
        var history: [NightSummary]
        /// The record of this night so far, of this sleep or an earlier one in the same study day.
        var record: NightSummary?
    }

    /// Reads all of it, or throws: a part that can't be read is never taken for an empty one.
    ///
    /// - Parameter history: The earlier nights, oldest first. They can tell which sleep this is.
    func read(
        at time: Date, calendar: Calendar, remembered: SleepStart?, history: [NightSummary]
    ) async throws -> Reading {
        let today = StudyDay(containing: time, calendar: calendar)
        let day: StudyDay
        var sleep: SleepStart
        if let last = Self.sleepThatGoesOn(
            at: time, today: today, remembered: remembered, history: history)
        {
            sleep = last
            // The day it began in, if that is remembered, also after 04:00 or a flight.
            day = StudyDay(of: last, calendar: calendar)
        } else {
            // The day of this moment. Only the date can come from an earlier sleep of the day, such as a nap,
            // so that both share a record. After travel, that date isn't 18:00 here.
            day = today
            let earlier = history.last { today.contains($0.plan.night) }
            sleep = SleepStart(night: earlier?.plan.night ?? today.night, start: time)
        }
        sleep.dayStart = day.start
        sleep.dayEnd = day.end
        let sessions = try await usableSessions(day.start, day.end)
        return Reading(
            time: time, sleep: sleep,
            sessions: sessions.filter {
                $0.end != nil && $0.endConfirmed && day.contains($0.start)
            },
            subjects: try await subjects.all(), history: history,
            record: history.last { $0.plan.night == sleep.night })
    }

    /// The last sleep, if a start at `time` continues it.
    private static func sleepThatGoesOn(
        at time: Date, today: StudyDay, remembered: SleepStart?, history: [NightSummary]
    ) -> SleepStart? {
        func goesOn(_ sleep: SleepStart) -> Bool {
            let age = time.timeIntervalSince(sleep.start)
            guard age >= 0, age < 12 * 3_600 else { return false }
            // From 18:00 on, a nap of today is over. Otherwise its 12 hours would end in the middle of the
            // night. It is 18:00 here that counts, as after a flight its own `night` can lie before or after
            // bedtime. A sleep of the day before never gets this far: from its last moment, 04:00, to 18:00 is
            // more than 12 hours.
            return !(sleep.start < today.night && time >= today.night)
        }
        // One in the future comes from a clock that was wrong. `<=` on dates would let in one that is no number.
        let remembered = remembered.flatMap {
            time.timeIntervalSince($0.start) >= 0 ? $0 : nil
        }
        if let remembered, goesOn(remembered) { return remembered }
        // A record that began after what is remembered: saving the memory failed that time.
        return
            history
            .map { SleepStart(night: $0.plan.night, start: $0.lightsOut) }
            .filter { $0.start > remembered?.start ?? .distantPast && goesOn($0) }
            .max { $0.start < $1.start }
    }
}

import Foundation
import NightcueCore

/// What the ``NightCoordinator`` reads before a night.
public struct StudyData: Sendable {
    let settle: @Sendable () async throws -> Void
    private let usableSessions: @Sendable (Date, Date) async throws -> [StudySession]
    private let subjects: any SubjectStore
    private let nights: any NightLogStore

    /// Creates the way to the data. Reads nothing.
    ///
    /// - Parameters:
    ///   - settle: Finishes a study session that still runs. Called with the study sound refused.
    ///   - usableSessions: Returns the sessions that start from the first date on and before the second one.
    ///   - subjects: Every subject.
    ///   - nights: The nights before.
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
    func read(at time: Date, calendar: Calendar, remembered: SleepStart?) async throws -> Reading {
        // First, as they can tell which sleep this is. The planner also works out from a year of nights whose
        // turn it is to stay uncued.
        let history = try await nights.nights(last: 365)
        let day: StudyDay
        let sleep: SleepStart
        if let last = Self.sleepThatGoesOn(
            at: time, calendar: calendar, remembered: remembered, history: history)
        {
            sleep = last
            day = Self.day(of: last, calendar: calendar)
        } else {
            day = StudyDay(containing: time, calendar: calendar)
            // After travel, an earlier night of this day can have another date than 18:00 here.
            let earlier = history.last { [day] in day.contains($0.plan.night) }
            sleep = SleepStart(night: earlier?.plan.night ?? day.night, start: time)
        }
        let sessions = try await usableSessions(day.start, day.end)
        return Reading(
            time: time, sleep: sleep,
            sessions: sessions.filter {
                $0.end != nil && $0.endConfirmed && day.contains($0.start)
            },
            subjects: try await subjects.all(), history: history,
            record: history.last { $0.plan.night == sleep.night })
    }

    /// The study day that a sleep belongs to. From the night's date and not from the first start: after a
    /// flight, that can be past 04:00.
    private static func day(of sleep: SleepStart, calendar: Calendar) -> StudyDay {
        StudyDay(containing: sleep.night, calendar: calendar)
    }

    /// The last sleep, if a start at `time` continues it.
    private static func sleepThatGoesOn(
        at time: Date, calendar: Calendar, remembered: SleepStart?, history: [NightSummary]
    ) -> SleepStart? {
        func goesOn(_ sleep: SleepStart) -> Bool {
            let age = time.timeIntervalSince(sleep.start)
            guard age >= 0, age < 12 * 3_600 else { return false }
            // Later on the same day another sleep begins. Otherwise a nap at noon would end the night at 00:00.
            return age < 8 * 3_600 || !day(of: sleep, calendar: calendar).contains(time)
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

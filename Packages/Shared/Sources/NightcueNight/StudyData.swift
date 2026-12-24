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

    /// The sleep that a start continues.
    struct Sleep {
        var night: Date
        var start: Date
        /// Nil if the sleep is only known from its record.
        var remembered: SleepStart?
    }

    /// Everything that tonight is planned from.
    struct Reading {
        /// When this start is.
        var time: Date
        /// The date that stands for this night, in its plan and its record.
        var night: Date
        /// The sleep that goes on; nil if another one begins.
        var sleep: Sleep?
        /// The usable sessions of the study day that the sleep belongs to.
        var sessions: [StudySession]
        var subjects: [Subject]
        var history: [NightSummary]
        /// The record of this night so far, of this sleep or an earlier one in the same study day.
        var record: NightSummary?

        /// When the sleep's first night started.
        var start: Date { sleep?.start ?? time }
    }

    /// Reads all of it, or throws: a part that can't be read is never taken for an empty one.
    func read(at time: Date, calendar: Calendar, remembered: SleepStart?) async throws -> Reading {
        // First, as they can tell which sleep this is. The planner also works out from a year of nights whose
        // turn it is to stay uncued.
        let history = try await nights.nights(last: 365)
        let sleep = Self.sleep(at: time, remembered: remembered, history: history)
        // From the night's date and not from the first start: after a flight, that can be past 04:00.
        let day = StudyDay(containing: sleep?.night ?? time, calendar: calendar)
        let night = sleep?.night ?? day.night
        let sessions = try await usableSessions(day.start, day.end)
        return Reading(
            time: time, night: night, sleep: sleep,
            sessions: sessions.filter {
                $0.end != nil && $0.endConfirmed && day.contains($0.start)
            },
            subjects: try await subjects.all(), history: history,
            record: history.last { $0.plan.night == night })
    }

    /// The sleep that a start at `time` continues; nil if it begins another one.
    private static func sleep(
        at time: Date, remembered: SleepStart?, history: [NightSummary]
    ) -> Sleep? {
        // Less than 12 hours before. A clock that was set back makes the difference negative.
        func isRecent(_ start: Date) -> Bool {
            (0..<43_200).contains(time.timeIntervalSince(start))
        }
        if let remembered, isRecent(remembered.start) {
            return Sleep(night: remembered.night, start: remembered.start, remembered: remembered)
        }
        // A record that began after what is remembered: saving the memory failed that time.
        let latest =
            history
            .filter { isRecent($0.lightsOut) && $0.lightsOut > remembered?.start ?? .distantPast }
            .max { $0.lightsOut < $1.lightsOut }
        return latest.map { Sleep(night: $0.plan.night, start: $0.lightsOut, remembered: nil) }
    }
}

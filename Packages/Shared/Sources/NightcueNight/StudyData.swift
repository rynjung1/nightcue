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
        var day: StudyDay
        var sessions: [StudySession]
        var subjects: [Subject]
        var history: [NightSummary]
    }

    /// Reads all of it, or throws: a part that can't be read is never taken for an empty one.
    func read(_ day: StudyDay) async throws -> Reading {
        let sessions = try await usableSessions(day.start, day.end)
        return Reading(
            day: day,
            sessions: sessions.filter {
                $0.end != nil && $0.endConfirmed && day.contains($0.start)
            },
            subjects: try await subjects.all(),
            // The planner works out from a year of nights whose turn it is to stay uncued.
            history: try await nights.nights(last: 365))
    }
}

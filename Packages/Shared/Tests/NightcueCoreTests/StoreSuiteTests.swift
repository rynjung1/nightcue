import Foundation
import NightcueCore
@testable import NightcueTestSupport
import Testing

// Task 12e: a store may take its time, but not forever.

/// Longer than the 3 seconds that the other suites allow.
private let slow = Duration.seconds(4)

/// Every kind of store. `deleteAll` takes `delay`, and so does `finish` with an unknown id, which is refused.
private final class SlowStore: SubjectStore, StudySessionStore, NightLogStore, SelfCheckStore {
    private let subjects = FakeSubjectStore()
    private let sessions = FakeStudySessionStore()
    private let nights = FakeNightLogStore()
    private let scores = FakeSelfCheckStore()
    private let delay: Duration

    init(_ delay: Duration) { self.delay = delay }

    func deleteAll() async throws {
        try await Task.sleep(for: delay)
        try await subjects.deleteAll()
        try await sessions.deleteAll()
        try await nights.deleteAll()
        try await scores.deleteAll()
    }

    func all() async throws -> [Subject] { try await subjects.all() }
    func save(_ subject: Subject) async throws { try await subjects.save(subject) }
    func delete(_ id: SubjectID) async throws { try await subjects.delete(id) }

    func begin(app: StudyApp, mode: ListeningMode, at time: Date) async throws -> StudySession {
        try await sessions.begin(app: app, mode: mode, at: time)
    }
    func finish(_ id: UUID, at time: Date, confirmed: Bool) async throws {
        do {
            try await sessions.finish(id, at: time, confirmed: confirmed)
        } catch StoreError.notFound {
            try await Task.sleep(for: delay)
            throw StoreError.notFound
        }
    }
    func assign(subject: SubjectID, to session: UUID, confirmed: Bool) async throws {
        try await sessions.assign(subject: subject, to: session, confirmed: confirmed)
    }
    func sessions(from: Date, to: Date) async throws -> [StudySession] {
        try await sessions.sessions(from: from, to: to)
    }

    func save(_ summary: NightSummary) async throws { try await nights.save(summary) }
    func nights(last count: Int) async throws -> [NightSummary] {
        try await nights.nights(last: count)
    }

    func save(_ score: SelfCheckScore) async throws { try await scores.save(score) }
    func scores(from: Date, to: Date) async throws -> [SelfCheckScore] {
        try await scores.scores(from: from, to: to)
    }
}

/// Runs the four suites at once.
private func violations(_ delay: Duration) async -> [[Violation]] {
    async let subjects = SubjectStoreConformance.run { SlowStore(delay) }
    async let sessions = StudySessionStoreConformance.run { SlowStore(delay) }
    async let nights = NightLogStoreConformance.run { SlowStore(delay) }
    async let scores = SelfCheckStoreConformance.run { SlowStore(delay) }
    return await [subjects, sessions, nights, scores]
}

/// Also for a call that has to be refused.
@Test(.timeLimit(.minutes(1))) func aStoreMayTakeFourSeconds() async {
    #expect(await violations(slow) == [[], [], [], []])
}

/// The suite of the sessions meets a refused call first.
@Test(.timeLimit(.minutes(3))) func aStoreThatNeverAnswersIsReportedOnce() async {
    let found = await violations(.seconds(1_000))
    #expect(
        found.map { $0.map(\.rule) } == [
            ["subject.deleteAll"], ["session.unknownID"], ["night.deleteAll"], ["score.deleteAll"],
        ])
    #expect(found.joined().allSatisfy { $0.detail.contains("took over 30.0 s") })
}

/// Only the stores get more time.
@Test func theOtherSuitesKeepTheirLimit() async {
    #expect(Report.timeLimit == 3)
    let report = Report()
    _ = try? await report.refuse("test.slow", "a slow refusal", StoreError.notFound) {
        try await Task.sleep(for: slow)
        throw StoreError.notFound
    }
    #expect(report.violations.map(\.rule) == ["test.slow"])
    // And a group after that is still checked.
    await report.group("test.next", { 1 }) { _ in report.fail("test.next", "was checked") }
    #expect(report.violations.map(\.rule) == ["test.slow", "test.next"])
}

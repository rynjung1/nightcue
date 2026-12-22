import Foundation
import NightcueCore
import NightcueTestSupport
import Testing

// Task 4. The fakes pass their suites, and each store below has one planted fault that its suite
// must report under the right rule.

@Test func fakeStoresPassTheirSuites() async {
    #expect(await SubjectStoreConformance.run { FakeSubjectStore() } == [])
    #expect(await StudySessionStoreConformance.run { FakeStudySessionStore() } == [])
    #expect(await NightLogStoreConformance.run { FakeNightLogStore() } == [])
    #expect(await SelfCheckStoreConformance.run { FakeSelfCheckStore() } == [])
}

private struct Unexpected: Error {}

private struct BrokenSubjects: SubjectStore {
    enum Fault: CaseIterable {
        case keepsOld, refusesUnknownDelete, ignoresDelete, ignoresDeleteAll
        var rule: String {
            switch self {
            case .keepsOld: "subject.replace"
            case .refusesUnknownDelete: "subject.deleteUnknown"
            case .ignoresDelete: "subject.delete"
            case .ignoresDeleteAll: "subject.deleteAll"
            }
        }
    }
    let fault: Fault
    let base = FakeSubjectStore()

    func all() async throws -> [Subject] { try await base.all() }
    func save(_ subject: Subject) async throws {
        if fault == .keepsOld, try await base.all().contains(where: { $0.id == subject.id }) {
            return
        }
        try await base.save(subject)
    }
    func delete(_ id: SubjectID) async throws {
        if fault == .ignoresDelete { return }
        if fault == .refusesUnknownDelete,
            try await !base.all().contains(where: { $0.id == id })
        {
            throw Unexpected()
        }
        try await base.delete(id)
    }
    func deleteAll() async throws { if fault != .ignoresDeleteAll { try await base.deleteAll() } }
}

@Test(arguments: BrokenSubjects.Fault.allCases)
private func subjectSuiteCatches(_ fault: BrokenSubjects.Fault) async {
    let found = await SubjectStoreConformance.run { BrokenSubjects(fault: fault) }
    #expect(found.map(\.rule).contains(fault.rule), "\(fault): \(found)")
}

private struct BrokenSessions: StudySessionStore {
    enum Fault: CaseIterable {
        case includesEnd, excludesStart, newestFirst, finishesOnce, ignoresUnknown
        case allowsEndBeforeStart, neverConfirms, ignoresDeleteAll
        var rule: String {
            switch self {
            case .includesEnd, .excludesStart: "session.range"
            case .newestFirst: "session.order"
            case .finishesOnce: "session.finishReplaces"
            case .ignoresUnknown: "session.unknownID"
            case .allowsEndBeforeStart: "session.endBeforeStart"
            case .neverConfirms: "session.assign"
            case .ignoresDeleteAll: "session.deleteAll"
            }
        }
    }
    let fault: Fault
    let base = FakeStudySessionStore()

    func begin(app: StudyApp, mode: ListeningMode, at time: Date) async throws -> StudySession {
        try await base.begin(app: app, mode: mode, at: time)
    }
    func finish(_ id: UUID, at time: Date) async throws {
        let known = try await base.sessions(from: .distantPast, to: .distantFuture)
        if fault == .finishesOnce, known.contains(where: { $0.id == id && $0.end != nil }) {
            return
        }
        do {
            try await base.finish(id, at: time)
        } catch StoreError.notFound where fault == .ignoresUnknown {
        } catch StoreError.endBeforeStart where fault == .allowsEndBeforeStart {}
    }
    func assign(subject: SubjectID, to session: UUID, confirmed: Bool) async throws {
        do {
            try await base.assign(
                subject: subject, to: session, confirmed: confirmed && fault != .neverConfirms)
        } catch StoreError.notFound where fault == .ignoresUnknown {}
    }
    func sessions(from: Date, to: Date) async throws -> [StudySession] {
        let found = try await base.sessions(
            from: fault == .excludesStart ? from.addingTimeInterval(0.001) : from,
            to: fault == .includesEnd ? to.addingTimeInterval(0.001) : to)
        return fault == .newestFirst ? found.reversed() : found
    }
    func deleteAll() async throws { if fault != .ignoresDeleteAll { try await base.deleteAll() } }
}

@Test(arguments: BrokenSessions.Fault.allCases)
private func sessionSuiteCatches(_ fault: BrokenSessions.Fault) async {
    let found = await StudySessionStoreConformance.run { BrokenSessions(fault: fault) }
    #expect(found.map(\.rule).contains(fault.rule), "\(fault): \(found)")
}

private struct BrokenNights: NightLogStore {
    enum Fault: CaseIterable {
        case keepsOld, newestFirst, returnsEarliest, countIgnoresSign, ignoresDeleteAll
        var rule: String {
            switch self {
            case .keepsOld: "night.replace"
            case .newestFirst: "night.order"
            case .returnsEarliest: "night.latest"
            case .countIgnoresSign: "night.nonPositiveCount"
            case .ignoresDeleteAll: "night.deleteAll"
            }
        }
    }
    let fault: Fault
    let base = FakeNightLogStore()

    func save(_ summary: NightSummary) async throws {
        if fault == .keepsOld,
            try await base.nights(last: .max).contains(where: {
                $0.plan.night == summary.plan.night
            })
        {
            return
        }
        try await base.save(summary)
    }
    func nights(last count: Int) async throws -> [NightSummary] {
        let all = try await base.nights(last: .max)
        switch fault {
        case .newestFirst: return try await base.nights(last: count).reversed()
        case .returnsEarliest: return Array(all.prefix(max(0, count)))
        case .countIgnoresSign where count <= 0: return all
        default: return try await base.nights(last: count)
        }
    }
    func deleteAll() async throws { if fault != .ignoresDeleteAll { try await base.deleteAll() } }
}

@Test(arguments: BrokenNights.Fault.allCases)
private func nightSuiteCatches(_ fault: BrokenNights.Fault) async {
    let found = await NightLogStoreConformance.run { BrokenNights(fault: fault) }
    #expect(found.map(\.rule).contains(fault.rule), "\(fault): \(found)")
}

private struct BrokenScores: SelfCheckStore {
    enum Fault: CaseIterable {
        case keepsOld, includesEnd, excludesStart, newestFirst, ignoresDeleteAll
        var rule: String {
            switch self {
            case .keepsOld: "score.replace"
            case .includesEnd, .excludesStart: "score.range"
            case .newestFirst: "score.order"
            case .ignoresDeleteAll: "score.deleteAll"
            }
        }
    }
    let fault: Fault
    let base = FakeSelfCheckStore()

    func save(_ score: SelfCheckScore) async throws {
        let all = try await base.scores(from: .distantPast, to: .distantFuture)
        if fault == .keepsOld,
            all.contains(where: { $0.subjectID == score.subjectID && $0.date == score.date })
        {
            return
        }
        try await base.save(score)
    }
    func scores(from: Date, to: Date) async throws -> [SelfCheckScore] {
        let found = try await base.scores(
            from: fault == .excludesStart ? from.addingTimeInterval(0.001) : from,
            to: fault == .includesEnd ? to.addingTimeInterval(0.001) : to)
        return fault == .newestFirst ? found.reversed() : found
    }
    func deleteAll() async throws { if fault != .ignoresDeleteAll { try await base.deleteAll() } }
}

@Test(arguments: BrokenScores.Fault.allCases)
private func scoreSuiteCatches(_ fault: BrokenScores.Fault) async {
    let found = await SelfCheckStoreConformance.run { BrokenScores(fault: fault) }
    #expect(found.map(\.rule).contains(fault.rule), "\(fault): \(found)")
}

/// Fails every call, as a store with a broken database would.
private struct DeadStore: SubjectStore, SelfCheckStore {
    func all() async throws -> [Subject] { throw Unexpected() }
    func save(_ subject: Subject) async throws { throw Unexpected() }
    func save(_ score: SelfCheckScore) async throws { throw Unexpected() }
    func scores(from: Date, to: Date) async throws -> [SelfCheckScore] { throw Unexpected() }
    func delete(_ id: SubjectID) async throws { throw Unexpected() }
    func deleteAll() async throws { throw Unexpected() }
}

@Test func aStoreThatAlwaysThrowsIsReportedNotSkipped() async {
    #expect(await SubjectStoreConformance.run { DeadStore() } != [])
    #expect(await SelfCheckStoreConformance.run { DeadStore() } != [])
    #expect(await SubjectStoreConformance.run { throw Unexpected() } != [])
}

import Foundation
import NightcueCore
import NightcueSessions
import NightcueTestSupport
import Testing

private let noon = Date(timeIntervalSince1970: 1_700_000_000.25)

/// Every session in the store, also one with an odd start.
private func all(_ store: any StudySessionStore) async throws -> [StudySession] {
    try await store.sessions(from: .distantPast, to: .distantFuture)
}

@Suite(.serialized) struct SessionStoreAcceptanceTests {
    @Test func sessionsFollowTheContract() async throws {
        let violations = await StudySessionStoreConformance.run {
            try await NightcueStores(folder: newFolder()).sessions
        }
        #expect(violations.isEmpty, "\(violations)")
    }

    /// Only a confirmed end counts, so the difference must survive.
    @Test func endsAreTheSameAfterOpeningAgain() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let subject = UUID()
        var expected: [StudySession] = []
        do {
            let store = try await NightcueStores(folder: folder).sessions
            for (hour, confirmed) in [(0.0, true), (1.0, false)] {
                var one = try await store.begin(
                    app: .googleDocs, mode: .overMusic, at: noon + hour * 3_600)
                try await store.assign(subject: subject, to: one.id, confirmed: !confirmed)
                try await store.finish(one.id, at: one.start + 1_800, confirmed: confirmed)
                (one.subjectID, one.subjectConfirmed) = (subject, !confirmed)
                (one.end, one.endConfirmed) = (one.start + 1_800, confirmed)
                expected.append(one)
            }
            expected.append(
                try await store.begin(app: .quizlet, mode: .alone, at: noon + 7_200))
        }
        let found = try await all(NightcueStores(folder: folder).sessions)
        #expect(found == expected)
        #expect(found.last?.end == nil)
        #expect(found.last?.endConfirmed == false)
    }

    /// The rules about sessions belong to the tracker. The store must not drop or end any by itself.
    @Test func theStoreHasNoRulesOfItsOwn() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let store = try await NightcueStores(folder: folder).sessions
        let short = try await store.begin(app: .googleDocs, mode: .alone, at: noon)
        try await store.finish(short.id, at: noon, confirmed: true)
        let long = try await store.begin(app: .googleDocs, mode: .alone, at: noon + 1)
        try await store.finish(long.id, at: noon + 90_000, confirmed: true)
        let first = try await store.begin(app: .googleDocs, mode: .alone, at: noon + 2)
        let second = try await store.begin(app: .googleDocs, mode: .alone, at: noon + 3)
        let found = try await all(store)
        #expect(found.map(\.id) == [short.id, long.id, first.id, second.id])
        #expect(found.map(\.end) == [noon, noon + 90_000, nil, nil])
    }

    @Test func refusalsAreThoseOfTheContractAndChangeNothing() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let store = try await NightcueStores(folder: folder).sessions
        await #expect(throws: StoreError.notFound) {
            try await store.finish(UUID(), at: noon, confirmed: true)
        }
        await #expect(throws: StoreError.notFound) {
            try await store.assign(subject: UUID(), to: UUID(), confirmed: true)
        }
        let one = try await store.begin(app: .quizlet, mode: .alone, at: noon)
        let notANumber = Date(timeIntervalSinceReferenceDate: .nan)
        for end in [noon - 1, notANumber] {
            await #expect(throws: StoreError.endBeforeStart) {
                try await store.finish(one.id, at: end, confirmed: true)
            }
        }
        #expect(try await all(store) == [one])
    }

    @Test func deletingSessionsLeavesNothingOfThemAndKeepsTheRest() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let stores = try await NightcueStores(folder: folder)
        let subject = Subject(
            id: UUID(), name: unusualName(), signatureID: SignatureID(rawValue: "sig-01"),
            studyApps: [], schedule: [])
        let score = SelfCheckScore(subjectID: subject.id, date: noon, score: 0.5)
        try await stores.subjects.save(subject)
        try await stores.selfChecks.save(score)
        let studied = UUID()
        let one = try await stores.sessions.begin(app: .googleDocs, mode: .alone, at: noon)
        try await stores.sessions.assign(subject: studied, to: one.id, confirmed: true)
        for id in [one.id, studied] {
            try #require(try !files(holding: id, under: folder).isEmpty)
        }

        try await stores.sessions.deleteAll()
        for id in [one.id, studied] {
            #expect(try files(holding: id, under: folder) == [])
        }
        #expect(try await all(stores.sessions).isEmpty)
        #expect(try await stores.subjects.all() == [subject])
        #expect(try await stores.selfChecks.scores(from: noon, to: noon + 1) == [score])
    }

    @Test func erasingRemovesSessionsToo() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let id: UUID
        do {
            let store = try await NightcueStores(folder: folder).sessions
            id = try await store.begin(app: .googleDocs, mode: .alone, at: noon).id
        }
        try await NightcueStores.erase(folder: folder)
        #expect(try files(holding: id, under: folder) == [])
        #expect(try await all(NightcueStores(folder: folder).sessions).isEmpty)
    }
}

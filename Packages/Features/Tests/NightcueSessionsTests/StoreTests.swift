import Foundation
import NightcueCore
import SQLite3
import SwiftData
import Testing

@testable import NightcueSessions

private func subject(_ name: String, id: SubjectID = UUID()) -> Subject {
    Subject(
        id: id, name: name, signatureID: SignatureID(rawValue: "sig-01"), studyApps: [.quizlet],
        schedule: [
            WeeklySlot(weekday: 6, startMinute: 900, endMinute: 950),
            WeeklySlot(weekday: 2, startMinute: 600, endMinute: 650),
        ])
}

/// What must not be in the store: Core Data can log the values of all of these but `data`.
@Model final class ModelWithOtherFields {
    enum Choice: String, Codable { case one }

    var id: UUID
    var day: Date?
    var count: Int
    var text: String
    var choice: Choice
    var data: Data

    init() { (id, count, text, choice, data) = (UUID(), 0, "", .one, Data()) }
}

/// The fields of the models that are anything but data.
private func fieldsThatAreNotData(in models: [any PersistentModel.Type]) -> [String] {
    Schema(models).entities.flatMap { entity in
        entity.attributes.filter { $0.valueType != Data.self }.map(\.name)
            + entity.relationships.map(\.name)
    }
}

/// Another connection to the store's file, to get in its way.
private final class Connection {
    private var database: OpaquePointer?

    init(_ folder: URL) throws {
        let path = StoreFolder(url: folder).database.path
        try #require(
            sqlite3_open_v2(path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
        sqlite3_busy_timeout(database, 1_000)
    }

    func run(_ statement: String) throws {
        let code = sqlite3_exec(database, statement, nil, nil, nil)
        try #require(code == SQLITE_OK, "\(statement): \(code)")
    }

    /// The first number that a query returns.
    func number(_ query: String) throws -> Int {
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        try #require(sqlite3_prepare_v2(database, query, -1, &statement, nil) == SQLITE_OK)
        try #require(sqlite3_step(statement) == SQLITE_ROW)
        return Int(sqlite3_column_int64(statement, 0))
    }

    deinit { sqlite3_close(database) }
}

private actor Flag {
    private(set) var isSet = false
    func set() { isSet = true }
}

@Suite struct StoreTests {
    private func withFolder(_ test: (URL) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await test(folder)
    }

    private func files(holding marks: [Mark], in folder: URL) throws -> [String] {
        try ByteSearch.traces(of: marks, under: folder).filter { !$0.found.isEmpty }.map(\.path)
    }

    private func isMarked(_ folder: URL) -> Bool {
        StoreFolder(url: folder).has(.cleanUp)
    }

    // MARK: Killed halfway

    @Test func killedAfterTheMarkAndBeforeTheDelete() async throws {
        try await withFolder { folder in
            let saved = subject("One")
            do {
                let file = try await StoreFile.open(folder)
                try await StoredSubjects(file: file).save(saved)
                try await file.noteCleanUpDue()
            }
            #expect(isMarked(folder))
            let store = try await NightcueStores(folder: folder).subjects
            #expect(try await store.all() == [saved])
            #expect(!isMarked(folder))
        }
    }

    @Test func killedAfterTheDeleteAndBeforeTheCleanUp() async throws {
        try await withFolder { folder in
            let mark = Mark("name")
            do {
                let file = try await StoreFile.open(folder)
                try await StoredSubjects(file: file).save(subject(mark.long))
                try await file.noteCleanUpDue()
                try await file.deleteRows(of: SubjectRecord.self)
            }
            #expect(isMarked(folder))
            try await waitUntilClosed(folder)
            #expect(try !files(holding: [mark], in: folder).isEmpty)
            let store = try await NightcueStores(folder: folder).subjects
            #expect(try await store.all().isEmpty)
            #expect(try files(holding: [mark], in: folder) == [])
            #expect(!isMarked(folder))
        }
    }

    // MARK: Failures

    /// The trigger makes an error inside SQLite, which stands for one like a full disk. A trigger
    /// that breaks a rule, `RAISE(ABORT)`, can't be used: Core Data takes it for two saves that
    /// collide, and ends the process.
    @Test func aFailedSaveChangesNothing() async throws {
        try await withFolder { folder in
            let store = try await NightcueStores(folder: folder).subjects
            let first = subject("One")
            try await store.save(first)
            let other = try Connection(folder)
            for event in ["INSERT", "UPDATE"] {
                try other.run(
                    "CREATE TRIGGER stop\(event) BEFORE \(event) ON ZSUBJECTRECORD "
                        + "BEGIN SELECT abs(-9223372036854775808); END")
            }
            let failing = [subject("Two"), subject("One renamed", id: first.id)]
            for one in failing {
                let error = await #expect(throws: NightcueStoresError.self) {
                    try await store.save(one)
                }
                #expect(error?.step == .write)
            }
            #expect(try await store.all() == [first])
            try other.run("DROP TRIGGER stopINSERT; DROP TRIGGER stopUPDATE")

            let third = subject("Three")
            try await store.save(third)
            #expect(try await Set(store.all()) == [first, third])
            let again = try await NightcueStores(folder: folder).subjects
            #expect(try await Set(again.all()) == [first, third])
        }
    }

    /// Core Data logs the text values of a row when two saves collide. That can't be tested, as it
    /// also ends the process, so no field may be text.
    @Test func everyFieldIsData() {
        #expect(!StoreFile.models.isEmpty)
        #expect(fieldsThatAreNotData(in: StoreFile.models) == [])
        // The check finds what it is there for.
        #expect(
            fieldsThatAreNotData(in: [ModelWithOtherFields.self]).sorted()
                == ["choice", "count", "day", "id", "text"])
    }

    @Test func aFailedChangeOfASessionIsThrownAndChangesNothing() async throws {
        try await withFolder { folder in
            let store = try await NightcueStores(folder: folder).sessions
            let start = Date(timeIntervalSinceReferenceDate: 700_000_000)
            func all(_ store: any StudySessionStore) async throws -> [StudySession] {
                try await store.sessions(from: start, to: start + 1_000)
            }
            let running = try await store.begin(app: .quizlet, mode: .alone, at: start)
            let other = try await store.begin(app: .paper, mode: .alone, at: start + 1)
            try await store.assign(subject: UUID(), to: other.id, confirmed: true)
            try await store.finish(other.id, at: start + 900, confirmed: false)
            let before = try await all(store)
            #expect(before.map(\.id) == [running.id, other.id])

            let connection = try Connection(folder)
            for event in ["INSERT", "UPDATE"] {
                try connection.run(
                    "CREATE TRIGGER stop\(event) BEFORE \(event) ON ZSESSIONRECORD "
                        + "BEGIN SELECT abs(-9223372036854775808); END")
            }
            func expectRefused(_ change: () async throws -> Void) async throws {
                let error = await #expect(throws: NightcueStoresError.self) { try await change() }
                #expect(error?.step == .write)
                #expect(try await all(store) == before)
            }
            try await expectRefused {
                _ = try await store.begin(app: .googleDocs, mode: .overMusic, at: start + 2)
            }
            for one in before {
                try await expectRefused {
                    try await store.finish(one.id, at: start + 950, confirmed: true)
                }
                try await expectRefused {
                    try await store.assign(subject: UUID(), to: one.id, confirmed: false)
                }
            }
            try connection.run("DROP TRIGGER stopINSERT; DROP TRIGGER stopUPDATE")

            // Nothing of it was only held back, and the store works on.
            #expect(try await all(NightcueStores(folder: folder).sessions) == before)
            try await store.finish(running.id, at: start + 600, confirmed: true)
            let last = try await store.begin(app: .googleDocs, mode: .alone, at: start + 3)
            let after = try await all(store)
            #expect(after.map(\.id) == [running.id, other.id, last.id])
            #expect(after.first?.end == start + 600)
        }
    }

    @Test func aFailedDeleteIsReportedAndCanBeRepeated() async throws {
        try await withFolder { folder in
            let mark = Mark("name")
            let file = try await StoreFile.open(folder, patience: .milliseconds(200))
            let store = StoredSubjects(file: file)
            let saved = subject(mark.short)
            try await store.save(saved)
            let other = try Connection(folder)
            try other.run(
                "CREATE TRIGGER stop BEFORE DELETE ON ZSUBJECTRECORD "
                    + "BEGIN SELECT abs(-9223372036854775808); END")
            let error = await #expect(throws: NightcueStoresError.self) {
                try await store.deleteAll()
            }
            #expect(error?.step == .write)
            #expect(try await store.all() == [saved])

            try other.run("DROP TRIGGER stop")
            try await store.deleteAll()
            #expect(try await store.all().isEmpty)
            #expect(try files(holding: [mark], in: folder) == [])
            #expect(!isMarked(folder))
        }
    }

    @Test func anErrorKeepsNoTextOfItsCause() {
        let cause = NSError(domain: "MATH", code: 7, userInfo: ["row": "MATH 239"])
        let error = NightcueStoresError(.write, cause)
        #expect(error == NightcueStoresError(.write, code: 7))
        #expect(!"\(error) \(error.localizedDescription)".contains("MATH"))
    }

    /// For example, an opening that meets an erasing says so, and not that it couldn't open.
    @Test func anErrorOfOursKeepsItsStep() {
        let error = #expect(throws: NightcueStoresError.self) {
            try StoreFile.attempt(.open) { throw NightcueStoresError(.erase, code: 3) }
        }
        #expect(error == NightcueStoresError(.erase, code: 3))
    }

    // MARK: During a clean-up

    @Test func aSaveDuringAHeldUpCleanUpSurvives() async throws {
        try await withFolder { folder in
            let mark = Mark("name")
            let file = try await StoreFile.open(folder, patience: .seconds(1))
            let store = StoredSubjects(file: file)
            try await store.save(subject(mark.long))
            let reader = try Connection(folder)
            try reader.run("BEGIN; SELECT * FROM sqlite_master")

            let deleting = Task { try await store.deleteAll() }
            while try await !store.all().isEmpty { try await Task.sleep(for: .milliseconds(5)) }
            let next = subject("Next")
            try await store.save(next)
            let error = await #expect(throws: NightcueStoresError.self) {
                try await deleting.value
            }
            #expect(error?.step == .cleanUp)
            #expect(isMarked(folder))
            #expect(try await store.all() == [next])

            try reader.run("COMMIT")
            let again = try await NightcueStores(folder: folder).subjects
            #expect(try await again.all() == [next])
            #expect(try files(holding: [mark], in: folder) == [])
            #expect(!isMarked(folder))
        }
    }

    @Test func aCancelledDeleteStillFinishes() async throws {
        try await withFolder { folder in
            let mark = Mark("name")
            let store = try await NightcueStores(folder: folder).subjects
            try await store.save(subject(mark.short))
            let deleting = Task {
                withUnsafeCurrentTask { $0?.cancel() }
                try await store.deleteAll()
            }
            try await deleting.value
            #expect(try await store.all().isEmpty)
            #expect(try files(holding: [mark], in: folder) == [])
        }
    }

    @Test func deletingWhileAnotherOpeningSavesAndDeletes() async throws {
        try await withFolder { folder in
            let store = try await NightcueStores(folder: folder).subjects
            let other = try await NightcueStores(folder: folder).subjects
            for _ in 0..<5 {
                let marks = (0..<10).map { Mark("old \($0)") }
                for mark in marks { try await store.save(subject(mark.short)) }
                try await withThrowingTaskGroup(of: Void.self) { group in
                    group.addTask { try await store.deleteAll() }
                    group.addTask { try await other.deleteAll() }
                    group.addTask {
                        for number in 0..<20 { try await other.save(subject("New \(number)")) }
                    }
                    try await group.waitForAll()
                }
                #expect(try files(holding: marks, in: folder) == [])
                #expect(!isMarked(folder))
            }
        }
    }

    @Test func twoOpeningsSavingTheSameSubjectsMakeOneRowEach() async throws {
        try await withFolder { folder in
            let store = try await NightcueStores(folder: folder).subjects
            let other = try await NightcueStores(folder: folder).subjects
            let ids = (0..<5).map { _ in UUID() }
            try await withThrowingTaskGroup(of: Void.self) { group in
                for opening in [store, other, store, other] {
                    group.addTask {
                        for number in 0..<50 {
                            let id = ids[number % ids.count]
                            try await opening.save(subject("Name \(number)", id: id))
                            if number % 7 == 0 { try await opening.delete(id) }
                        }
                    }
                }
                try await group.waitForAll()
            }
            for id in ids { try await store.save(subject("Last", id: id)) }
            #expect(try await store.all().count == ids.count)
            #expect(try await Set(other.all().map(\.id)) == Set(ids))
        }
    }

    // MARK: Old changes

    private func rememberedChanges(_ folder: URL) throws -> Int {
        try Connection(folder).number("SELECT COUNT(*) FROM ACHANGE")
    }

    @Test func aHistoryThatCannotBeDeletedDoesNotKeepTheStoreClosed() async throws {
        try await withFolder { folder in
            let one = subject("One")
            let score = SelfCheckScore(subjectID: one.id, date: .now, score: 0.5)
            do {
                let stores = try await NightcueStores(folder: folder)
                try await stores.subjects.save(one)
                try await stores.selfChecks.save(score)
            }
            var other: Connection? = try Connection(folder)
            for table in ["ACHANGE", "ATRANSACTION"] {
                try other?.run(
                    "CREATE TRIGGER stop\(table) BEFORE DELETE ON \(table) "
                        + "BEGIN SELECT abs(-9223372036854775808); END")
            }
            func expectAllKept(_ stores: NightcueStores) async throws {
                #expect(!stores.wasCleanUpDueAtOpening)
                #expect(await !stores.isCleanUpDue())
                #expect(try await stores.subjects.all() == [one])
                let scores = try await stores.selfChecks.scores(
                    from: .distantPast, to: .distantFuture)
                #expect(scores == [score])
            }
            do {
                let stores = try await NightcueStores(folder: folder)
                #expect(try rememberedChanges(folder) == 2, "The trigger didn't stop anything")
                try await expectAllKept(stores)
                try await stores.subjects.save(one)
            }
            try other?.run("DROP TRIGGER stopACHANGE; DROP TRIGGER stopATRANSACTION")
            other = nil
            do {
                let stores = try await NightcueStores(folder: folder)
                #expect(try rememberedChanges(folder) == 0)
                try await expectAllKept(stores)
            }
            // The failure doesn't keep the store open once it is let go.
            try await NightcueStores.erase(folder: folder)
            #expect(try StoreFolder(url: folder).storeFiles().isEmpty)
        }
    }

    @Test func aStoreCanBeErasedAfterAFailedCleanUpAndAGoodSave() async throws {
        try await withFolder { folder in
            var other: Connection?
            do {
                let file = try await StoreFile.open(folder, patience: .milliseconds(200))
                let store = StoredSubjects(file: file)
                try await store.save(subject("One"))
                other = try Connection(folder)
                try other?.run(
                    "CREATE TRIGGER stop BEFORE DELETE ON ACHANGE "
                        + "BEGIN SELECT abs(-9223372036854775808); END")
                let error = await #expect(throws: NightcueStoresError.self) {
                    try await store.deleteAll()
                }
                #expect(error?.step == .cleanUp)
                try other?.run("DROP TRIGGER stop")
                try await store.save(subject("Two"))
            }
            other = nil
            try await NightcueStores.erase(folder: folder)
            #expect(try StoreFolder(url: folder).storeFiles().isEmpty)
        }
    }

    @Test func forgettingChangesIsNoCleanUp() async throws {
        try await withFolder { folder in
            let mark = Mark("name")
            let reader: Connection
            do {
                let file = try await StoreFile.open(folder)
                try await StoredSubjects(file: file).save(subject(mark.long))
                reader = try Connection(folder)
                try reader.run("BEGIN; SELECT * FROM sqlite_master")
                try await file.noteCleanUpDue()
                try await file.deleteRows(of: SubjectRecord.self)
            }
            // The reader stops the clean-up, but not the deleting of the history after it.
            let stores = try await NightcueStores(folder: folder)
            #expect(stores.wasCleanUpDueAtOpening)
            #expect(await stores.isCleanUpDue())
            #expect(try !files(holding: [mark], in: folder).isEmpty)
            try reader.run("COMMIT")
        }
    }

    @Test func openingWhileAnotherOpeningSavesLosesNothing() async throws {
        try await withFolder { folder in
            let store = try await NightcueStores(folder: folder).subjects
            let isDone = Flag()
            async let openings: Void = {
                do {
                    for _ in 0..<20 { _ = try await NightcueStores(folder: folder).subjects.all() }
                } catch {
                    await isDone.set()
                    throw error
                }
                await isDone.set()
            }()
            // Each save is a new subject, so one that is lost stays lost. The saving goes on until
            // the openings are over, so they lie between the first save and the last.
            var saved: Set<Subject> = []
            repeat {
                let one = subject("Name \(saved.count)")
                try await store.save(one)
                saved.insert(one)
            } while await !isDone.isSet
            try await openings
            let last = subject("Last")
            try await store.save(last)
            saved.insert(last)

            let all = try await store.all()
            #expect(all.count == saved.count)
            #expect(Set(all) == saved)
            let again = try await NightcueStores(folder: folder).subjects
            #expect(try await Set(again.all()) == saved)
        }
    }

    // MARK: Erasing

    @Test func aStoreCanBeErasedAfterAFailedSaveAndAGoodOne() async throws {
        try await withFolder { folder in
            func failAndGoOn() async throws {
                let store = try await NightcueStores(folder: folder).subjects
                let other = try Connection(folder)
                try other.run(
                    "CREATE TRIGGER stop BEFORE INSERT ON ZSUBJECTRECORD "
                        + "BEGIN SELECT abs(-9223372036854775808); END")
                await #expect(throws: NightcueStoresError.self) {
                    try await store.save(subject("One"))
                }
                try other.run("DROP TRIGGER stop")
                try await store.save(subject("Two"))
            }
            try await failAndGoOn()
            try await NightcueStores.erase(folder: folder)
            #expect(try StoreFolder(url: folder).storeFiles().isEmpty)
        }
    }

    @Test func erasingGoesOnOnceSQLiteHasClosedTheFile() async throws {
        try await withFolder { folder in
            // Erasing waits for half a second. Under load this test can be late to close the
            // connection, or the erasing late to begin. Neither shows anything, so it tries again.
            for _ in 0..<10 {
                try await NightcueStores(folder: folder).subjects.save(subject("One"))
                var other: Connection? = try Connection(folder)
                try other?.run("SELECT * FROM sqlite_master")
                let clock = ContinuousClock()
                let start = clock.now
                let erasing = Task {
                    let began = clock.now
                    try await NightcueStores.erase(folder: folder)
                    return (began: began, ended: clock.now)
                }
                try await Task.sleep(for: .milliseconds(100))
                let closing = clock.now
                other = nil
                let result = await erasing.result
                if case .failure = result, closing - start > .milliseconds(400) { continue }
                let times = try result.get()
                guard times.began < closing else { continue }
                #expect(times.ended > closing)
                #expect(try StoreFolder(url: folder).storeFiles().isEmpty)
                return
            }
            Issue.record("Not once in time, so this test shows nothing")
        }
    }

    @Test func erasingWaitsUntilSQLiteHasClosedTheFile() async throws {
        try await withFolder { folder in
            let one = subject("One")
            try await NightcueStores(folder: folder).subjects.save(one)
            let path = StoreFolder(url: folder).database.path
            var other: Connection? = try Connection(folder)
            try other?.run("SELECT * FROM sqlite_master")
            #expect(isInUse(path))
            let error = await #expect(throws: NightcueStoresError.self) {
                try await NightcueStores.erase(folder: folder)
            }
            #expect(error?.step == .stillOpen)
            #expect(!StoreFolder(url: folder).has(.erase))
            #expect(try await NightcueStores(folder: folder).subjects.all() == [one])

            other = nil
            try await NightcueStores.erase(folder: folder)
            #expect(try StoreFolder(url: folder).storeFiles().isEmpty)
            #expect(!isInUse(path))
        }
    }

    // MARK: Values

    @Test func keepsUnusualNamesAndTheOrderOfClassTimes() async throws {
        try await withFolder { folder in
            let saved = [
                "", " ", "数学 📐", "e\u{301}", "a\"b'c\\", String(repeating: "x", count: 50_000),
            ]
            .map { subject($0) }
            let store = try await NightcueStores(folder: folder).subjects
            for one in saved { try await store.save(one) }
            let found = try await NightcueStores(folder: folder).subjects.all()
            #expect(found.count == saved.count)
            #expect(Set(found) == Set(saved))
        }
    }

    @Test func aSecondOpeningSeesARename() async throws {
        try await withFolder { folder in
            let store = try await NightcueStores(folder: folder).subjects
            let other = try await NightcueStores(folder: folder).subjects
            let first = subject("One")
            try await store.save(first)
            #expect(try await other.all() == [first])
            let renamed = subject("Two", id: first.id)
            try await store.save(renamed)
            #expect(try await other.all() == [renamed])
            try await other.save(first)
            #expect(try await store.all() == [first])
        }
    }
}

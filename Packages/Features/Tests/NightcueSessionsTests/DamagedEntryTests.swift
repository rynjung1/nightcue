import Foundation
import NightcueCore
import SQLite3
import SwiftData
import Testing

@testable import NightcueSessions

private let nine = Date(timeIntervalSinceReferenceDate: 721_692_800)

private func night(at start: Date, signature: String = "sig-01") -> NightSummary {
    NightSummary(
        plan: NightPlan(
            night: start, cued: [], uncuedControl: nil, isAdaptationNight: true,
            controlSignature: SignatureID(rawValue: signature), cueWindow: 900...10_800,
            cueInterval: 10, maxCueTime: 1_800, ceiling: DBFS(value: -40)),
        lightsOut: start, sleepOnset: nil, cues: [], stops: [], healthStages: [])
}

private func run(_ statement: String, on database: OpaquePointer?) throws {
    let code = sqlite3_exec(database, statement, nil, nil, nil)
    try #require(code == SQLITE_OK, "\(statement): \(code)")
}

/// The real store in a folder of its own, with a small patience.
@Suite(.timeLimit(.minutes(5))) struct DamagedEntryTests {
    private func withFolder(_ test: (URL) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await test(folder)
    }

    private func withFile(_ test: (StoreFile, URL) async throws -> Void) async throws {
        try await withFolder { folder in
            try await test(try await StoreFile.open(folder, patience: .milliseconds(300)), folder)
        }
    }

    /// Another connection to the file, to get in the store's way.
    private func withConnection(
        _ folder: URL, _ test: (OpaquePointer?) async throws -> Void
    ) async throws {
        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        let path = StoreFolder(url: folder).database.path
        try #require(sqlite3_open_v2(path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
        sqlite3_busy_timeout(database, 1_000)
        try await test(database)
    }

    private func addNight(_ file: StoreFile, at date: Date = nine, content: String) async throws {
        try await file.write { context in
            let record = try NightRecord(night(at: date))
            record.content = Data(content.utf8)
            context.insert(record)
        }
    }

    private func addSession(_ file: StoreFile, at date: Date = nine, content: String) async throws {
        try await file.write { context in
            let record = try SessionRecord(
                StudySession(
                    id: UUID(), app: .paper, subjectID: nil, subjectConfirmed: false, mode: .alone,
                    start: date, end: nil, endConfirmed: false))
            record.content = Data(content.utf8)
            context.insert(record)
        }
    }

    private func changeNights(_ file: StoreFile, to content: String) async throws {
        try await file.write { context in
            for record in try context.fetch(FetchDescriptor<NightRecord>()) {
                record.content = Data(content.utf8)
            }
        }
    }

    private func found(_ file: StoreFile) async throws -> [DamagedEntry] {
        try await file.read { try $0.damagedEntries() }
    }

    private func isInFiles(_ mark: Mark, _ folder: URL) throws -> Bool {
        try ByteSearch.traces(of: [mark], under: folder).contains { !$0.found.isEmpty }
    }

    // MARK: Which entry

    /// Also if a clean-up was due before: that note has to stay.
    @Test(arguments: [false, true]) func oneThatWasChangedStaysAlsoIfItIsStillDamaged(
        isDue: Bool
    ) async throws {
        try await withFile { file, folder in
            try await addNight(file, content: "broken")
            let entry = try #require(try await found(file).first)
            try await changeNights(file, to: "broken in another way")
            if isDue { try await file.noteCleanUpDue() }
            let error = await #expect(throws: NightcueStoresError.self) {
                try await file.delete(entry)
            }
            #expect(error?.step == .entryChanged)
            #expect(await file.isCleanUpDue == isDue)
            let now = try await found(file)
            #expect(now.count == 1 && now.first?.id != entry.id)
            try await file.delete(try #require(now.first))
            #expect(try await found(file).isEmpty)
            #expect(await !file.isCleanUpDue)
        }
    }

    /// The last look, inside the write, for a change after the first one.
    @Test func theWriteItselfLooksAgain() async throws {
        try await withFile { file, _ in
            try await addNight(file, content: "broken")
            let entry = try #require(try await found(file).first)
            try await StoredNights(file: file).save(night(at: nine))
            await #expect(throws: NightcueStoresError(.entryChanged, code: 0)) {
                try await file.deleteRow(of: entry)
            }
            #expect(try await StoredNights(file: file).nights(last: 9).count == 1)
        }
    }

    /// Their contents are the same too, and so are the numbers of their rows for the two kinds.
    @Test func ofSeveralWithOneDateOnlyTheChosenOneGoes() async throws {
        try await withFile { file, _ in
            for _ in 1...2 {
                try await addNight(file, content: "broken")
                try await addSession(file, content: "broken")
            }
            let all = try await found(file)
            #expect(all.map(\.kind) == [.session, .session, .night, .night])
            #expect(Set(all.map(\.id)).count == 4)
            #expect(try await found(file).map(\.id) == all.map(\.id))
            var left = all.map(\.id)
            for index in [2, 0] {
                try await file.delete(all[index])
                left.removeAll { $0 == all[index].id }
                #expect(try await found(file).map(\.id) == left)
            }
        }
    }

    @Test func theOldestComesFirstAndNoDateLast() async throws {
        try await withFile { file, _ in
            for date in [Double.nan, .infinity, 200, 100] {
                try await addNight(
                    file, at: Date(timeIntervalSinceReferenceDate: date), content: "broken")
            }
            try await addSession(
                file, at: Date(timeIntervalSinceReferenceDate: 150), content: "broken")
            let dates = try await found(file).map(\.date?.timeIntervalSinceReferenceDate)
            #expect(dates == [100, 150, 200, nil, nil])
        }
    }

    /// Such a night was saved on purpose, see `keepsNightsWithOddDates`.
    @Test func aHealthyNightWithAnOddDateIsNotNamed() async throws {
        try await withFile { file, _ in
            for date in [Double.nan, .infinity] {
                let odd = Date(timeIntervalSinceReferenceDate: date)
                try await StoredNights(file: file).save(night(at: odd))
            }
            #expect(try await found(file).isEmpty)
        }
    }

    /// The field is cut off, or its bytes are no number.
    @Test(arguments: [7, 8]) func savingANightPutsItsDamagedDateRight(length: Int) async throws {
        try await withFile { file, _ in
            func fields() async throws -> [Data] {
                try await file.read { try $0.fetch(FetchDescriptor<NightRecord>()).map(\.night) }
            }
            // Neither its field nor its content gives a date, so it is no match.
            try await addNight(file, at: nine + 86_400, content: "broken")
            try await StoredNights(file: file).save(night(at: nine))
            try await file.write { context in
                for record in try context.fetch(FetchDescriptor<NightRecord>()) {
                    record.night = Data(repeating: 0xFF, count: length)
                }
            }
            try await StoredNights(file: file).save(night(at: nine, signature: "sig-02"))
            let found = try await fields()
            #expect(found.count == 2)
            #expect(found.contains(RecordCoding.bytes(of: nine)))
        }
    }

    @Test func oneThatIsGoneLeavesTheNoteOfAnotherDeletion() async throws {
        try await withFile { file, _ in
            try await addNight(file, content: "broken")
            let entry = try #require(try await found(file).first)
            try await file.delete(entry)
            try await file.delete(entry)
            #expect(await !file.isCleanUpDue)
            try await file.noteCleanUpDue()
            try await file.delete(entry)
            #expect(await file.isCleanUpDue)
        }
    }

    /// The screen may still show the question while everything is erased.
    @Test func anEntryDoesNotKeepTheStoreOpen() async throws {
        try await withFolder { folder in
            func find() async throws -> DamagedEntry {
                let file = try await StoreFile.open(folder)
                try await addNight(file, content: "broken")
                return try #require(try await found(file).first)
            }
            let entry = try await find()
            try await NightcueStores.erase(folder: folder)
            let stores = try await NightcueStores(folder: folder)
            try await stores.delete(entry)
            #expect(entry.date == nine)
        }
    }

    // MARK: Cut short and failures

    @Test func killedAfterTheNoteAndBeforeTheDeletion() async throws {
        try await withFolder { folder in
            func start() async throws {
                let file = try await StoreFile.open(folder)
                try await addNight(file, content: "broken")
                try await file.noteCleanUpDue()
            }
            try await start()
            let stores = try await NightcueStores(folder: folder)
            #expect(stores.wasCleanUpDueAtOpening)
            #expect(await !stores.isCleanUpDue())
            let entry = try #require(try await stores.damagedEntries().first)
            try await stores.delete(entry)
            #expect(try await stores.damagedEntries().isEmpty)
        }
    }

    @Test func killedAfterTheDeletionAndBeforeTheCleanUp() async throws {
        try await withFolder { folder in
            let mark = Mark("content")
            func start() async throws {
                let file = try await StoreFile.open(folder)
                try await addNight(file, content: mark.long)
                let entry = try #require(try await found(file).first)
                try await file.noteCleanUpDue()
                #expect(try await file.deleteRow(of: entry))
            }
            try await start()
            try await waitUntilClosed(folder)
            #expect(try isInFiles(mark, folder))
            let stores = try await NightcueStores(folder: folder)
            #expect(try await stores.damagedEntries().isEmpty)
            #expect(try !isInFiles(mark, folder))
            #expect(await !stores.isCleanUpDue())
        }
    }

    @Test func aReaderThatHoldsUpTheCleanUp() async throws {
        try await withFile { file, folder in
            let mark = Mark("content")
            try await addNight(file, content: mark.long)
            let entry = try #require(try await found(file).first)
            try await withConnection(folder) { reader in
                try run("BEGIN; SELECT * FROM sqlite_master", on: reader)
                let error = await #expect(throws: NightcueStoresError.self) {
                    try await file.delete(entry)
                }
                #expect(error?.step == .cleanUp)
                #expect(try await found(file).isEmpty)
                #expect(await file.isCleanUpDue)
                try run("COMMIT", on: reader)
            }
            let next = try await NightcueStores(folder: folder)
            #expect(await !next.isCleanUpDue())
            #expect(try !isInFiles(mark, folder))
        }
    }

    /// The mark is made, but can't be brought to the disk.
    @Test(arguments: [false, true]) func aNoteThatFailsHalfWayDoesNotStay(
        isDue: Bool
    ) async throws {
        try await withFolder { folder in
            var steps = FileSteps()
            steps.sync = { _ in throw CocoaError(.fileWriteUnknown) }
            let file = try await StoreFile.open(folder, steps: steps)
            try await addNight(file, content: "broken")
            let entry = try #require(try await found(file).first)
            if isDue { try StoreFolder(url: folder).write(.cleanUp) }
            let error = await #expect(throws: NightcueStoresError.self) {
                try await file.delete(entry)
            }
            #expect(error?.step == .noteCleanUp)
            #expect(await file.isCleanUpDue == isDue)
            #expect(try await found(file).map(\.id) == [entry.id])
        }
    }

    /// As with a full phone. The trigger is the one of `aFailedSaveChangesNothing`.
    @Test(arguments: [false, true]) func aFailedDeletionChangesNothing(isDue: Bool) async throws {
        try await withFile { file, folder in
            try await addNight(file, content: "broken")
            let entry = try #require(try await found(file).first)
            if isDue { try await file.noteCleanUpDue() }
            try await withConnection(folder) { other in
                try run(
                    "CREATE TRIGGER stop BEFORE DELETE ON ZNIGHTRECORD "
                        + "BEGIN SELECT abs(-9223372036854775808); END", on: other)
                let error = await #expect(throws: NightcueStoresError.self) {
                    try await file.delete(entry)
                }
                #expect(error?.step == .write)
                #expect(try await found(file).map(\.id) == [entry.id])
                #expect(await file.isCleanUpDue == isDue)
                try run("DROP TRIGGER stop", on: other)
            }
            try await file.delete(entry)
            #expect(try await found(file).isEmpty)
            #expect(await !file.isCleanUpDue)
        }
    }
}

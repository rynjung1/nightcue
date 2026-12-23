import Foundation
import SQLite3
import SwiftData
import Testing

// Task 2a: which way of deleting leaves no old text in the store's files. The models are thrown
// away with the experiment. The findings are in docs/workstreams/ws1-sessions-log.md.

@Model final class DeletedNote {
    var key: Int
    var short: String
    var long: String

    init(key: Int, short: String, long: String) {
        self.key = key
        self.short = short
        self.long = long
    }
}

/// Stands for the data of another store in the same container.
@Model final class KeptNote {
    var text: String

    init(text: String) { self.text = text }
}

enum Method: String, CaseIterable, Sendable {
    case rows
    case rowsAndHistory
    case eraseSameContext
    case eraseNewContext
    case eraseNewContainer
    case vacuum

    /// The methods that don't end the test process. After `erase()`, a read with the same context
    /// is a fatal error in SwiftData, and a save with a new context of the same container ends the
    /// process too. To see that again, run the test with those cases: each stops the whole run.
    static let survivable: [Method] = [.rows, .rowsAndHistory, .eraseNewContainer, .vacuum]
}

enum Situation: String, CaseIterable, Sendable {
    case oneRun
    case openedAgain
}

struct SQLiteFailure: Error {
    let step: String
    let code: Int32
}

@ModelActor actor ExperimentStore {
    func write(key: Int, short: Mark, long: Mark) throws {
        let rows = try modelContext.fetch(
            FetchDescriptor<DeletedNote>(predicate: #Predicate { $0.key == key }))
        if let row = rows.first {
            row.short = short.short
            row.long = long.long
        } else {
            modelContext.insert(DeletedNote(key: key, short: short.short, long: long.long))
        }
        try modelContext.save()
    }

    func addKept(_ text: String) throws {
        modelContext.insert(KeptNote(text: text))
        try modelContext.save()
    }

    func deleteRows() throws {
        for row in try modelContext.fetch(FetchDescriptor<DeletedNote>()) {
            modelContext.delete(row)
        }
        try modelContext.save()
    }

    func deleteHistory() throws {
        try modelContext.deleteHistory(HistoryDescriptor<DefaultHistoryTransaction>())
    }

    func historyCount() throws -> Int {
        try modelContext.fetchHistory(HistoryDescriptor<DefaultHistoryTransaction>()).count
    }

    func shorts() throws -> [String] {
        try modelContext.fetch(FetchDescriptor<DeletedNote>(sortBy: [SortDescriptor(\.key)]))
            .map(\.short)
    }

    func kept() throws -> [String] {
        try modelContext.fetch(FetchDescriptor<KeptNote>()).map(\.text)
    }
}

/// Rewrites the store without its free pages, then empties the `-wal` file, over a connection of
/// its own. The temporary copy stays in memory, so that it isn't written outside the folder.
func vacuumAndTruncate(_ file: URL) throws {
    var database: OpaquePointer?
    let opened = sqlite3_open_v2(file.path, &database, SQLITE_OPEN_READWRITE, nil)
    defer { sqlite3_close(database) }
    guard opened == SQLITE_OK else { throw SQLiteFailure(step: "open", code: opened) }
    sqlite3_busy_timeout(database, 2_000)
    for step in ["PRAGMA temp_store = MEMORY", "VACUUM"] {
        let code = sqlite3_exec(database, step, nil, nil, nil)
        guard code == SQLITE_OK else { throw SQLiteFailure(step: step, code: code) }
    }
    let code = sqlite3_wal_checkpoint_v2(database, nil, SQLITE_CHECKPOINT_TRUNCATE, nil, nil)
    guard code == SQLITE_OK else { throw SQLiteFailure(step: "truncate", code: code) }
}

/// What one run showed.
struct Run: Sendable {
    var afterDelete: [FileTraces] = []
    var afterRelease: [FileTraces] = []
    var problems: [String] = []
    var keptSurvived = true
    /// Entries left in SwiftData's change history after the delete.
    var history = -1
}

@Suite(.serialized) struct DeletionExperiment {
    private static let rowCount = 3

    private func open(_ folder: URL) throws -> ModelContainer {
        let configuration = ModelConfiguration(
            url: folder.appending(path: "test.store"), cloudKitDatabase: .none)
        return try ModelContainer(
            for: DeletedNote.self, KeptNote.self, configurations: configuration)
    }

    /// Saves a new value in every row and returns its marks.
    private func save(version: Int, in store: ExperimentStore) async throws -> [Mark] {
        var marks: [Mark] = []
        for key in 0..<Self.rowCount {
            let short = Mark("short v\(version) row \(key)")
            let long = Mark("long v\(version) row \(key)")
            try await store.write(key: key, short: short, long: long)
            marks += [short, long]
        }
        return marks
    }

    private func delete(_ method: Method, _ container: ModelContainer, _ store: ExperimentStore)
        async throws
    {
        switch method {
        case .rows:
            try await store.deleteRows()
        case .rowsAndHistory:
            try await store.deleteRows()
            try await store.deleteHistory()
        case .eraseSameContext, .eraseNewContext, .eraseNewContainer:
            try container.erase()
        case .vacuum:
            try await store.deleteRows()
            try await store.deleteHistory()
            let file = try #require(container.configurations.first?.url)
            try vacuumAndTruncate(file)
        }
    }

    /// Writes, deletes and searches, and returns the container only weakly.
    private func useStore(
        _ method: Method, _ situation: Situation, saveAfter: Bool, folder: URL, run: inout Run,
        marks: inout [Mark]
    ) async throws -> () -> Bool {
        if situation == .openedAgain {
            let store = ExperimentStore(modelContainer: try open(folder))
            marks += try await save(version: 1, in: store)
            marks += try await save(version: 2, in: store)
        }
        let container = try open(folder)
        var store = ExperimentStore(modelContainer: container)
        if situation == .oneRun {
            marks += try await save(version: 1, in: store)
            marks += try await save(version: 2, in: store)
        }
        try await store.addKept("kept")
        let current = try await save(version: 3, in: store)
        marks += current

        let before = try ByteSearch.traces(of: marks, under: folder)
        for mark in current {
            let isThere = before.contains { $0.found[mark.label] == .whole }
            #expect(isThere, "Invalid run: \(mark.label) was not found before the delete")
        }

        do { try await delete(method, container, store) } catch {
            run.problems.append("delete threw \(error)")
        }
        run.afterDelete = try ByteSearch.traces(of: marks, under: folder)

        do {
            if method == .eraseNewContext { store = ExperimentStore(modelContainer: container) }
            if method == .eraseNewContainer {
                store = ExperimentStore(modelContainer: try open(folder))
            }
            let left = try await store.shorts()
            if !left.isEmpty { run.problems.append("\(left.count) rows left in the same run") }
            run.keptSurvived = try await store.kept() == ["kept"]
            run.history = try await store.historyCount()
        } catch { run.problems.append("read in the same run threw \(error)") }
        if saveAfter {
            await check("same run", store, key: 100, expected: 1, run: &run)
        }
        return { [weak container] in container == nil }
    }

    /// Saves one more row and reads it back.
    private func check(
        _ when: String, _ store: ExperimentStore, key: Int, expected: Int, run: inout Run
    ) async {
        let new = Mark("new")
        do {
            try await store.write(key: key, short: new, long: new)
            let shorts = try await store.shorts()
            if shorts.last != new.short || shorts.count != expected {
                run.problems.append("\(when): wrong rows after a save")
            }
        } catch { run.problems.append("save, \(when), threw \(error)") }
    }

    private func perform(_ method: Method, _ situation: Situation, saveAfter: Bool) async throws
        -> Run
    {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        var run = Run()
        var marks: [Mark] = []
        let isReleased = try await useStore(
            method, situation, saveAfter: saveAfter, folder: folder, run: &run, marks: &marks)
        for _ in 0..<100 where !isReleased() { try await Task.sleep(for: .milliseconds(20)) }
        if !isReleased() { run.problems.append("the container was not released") }
        run.afterRelease = try ByteSearch.traces(of: marks, under: folder)

        do {
            let store = ExperimentStore(modelContainer: try open(folder))
            let before = try await store.shorts().count
            if before != (saveAfter ? 1 : 0) {
                run.problems.append("opened again: \(before) rows")
            }
            await check("opened again", store, key: 200, expected: before + 1, run: &run)
        } catch { run.problems.append("opening again threw \(error)") }
        return run
    }

    /// One line per file: its sizes, how many runs left something in it, and what.
    private func describe(_ runs: [[FileTraces]]) -> [String] {
        var lines: [String] = []
        for path in Set(runs.flatMap { $0.map(\.path) }).sorted() {
            let files = runs.compactMap { $0.first { $0.path == path } }
            let dirty = files.filter { !$0.found.isEmpty }
            var kinds: [String: Int] = [:]
            for (label, trace) in dirty.flatMap({ Array($0.found) }) {
                let kind = label.split(separator: " ").prefix(2).joined(separator: " ")
                kinds["\(kind) \(trace)", default: 0] += 1
            }
            let sizes = Set(files.map(\.size)).sorted().map(String.init).joined(separator: "/")
            let found = kinds.sorted { $0.key < $1.key }.map { "\($0.key) x\($0.value)" }
            lines.append(
                "\(path) [\(sizes) bytes, in \(files.count) of \(runs.count)]: "
                    + (dirty.isEmpty
                        ? "clean"
                        : "text in \(dirty.count) runs: " + found.joined(separator: ", ")))
        }
        return lines
    }

    @Test(arguments: Method.survivable, Situation.allCases)
    func compare(method: Method, situation: Situation) async throws {
        for saveAfter in [false, true] {
            var runs: [Run] = []
            for _ in 0..<5 {
                runs.append(try await perform(method, situation, saveAfter: saveAfter))
            }
            let kept = runs.filter(\.keptSurvived).count
            var lines = ["RESULT \(method) \(situation) saveAfter=\(saveAfter)"]
            lines += describe(runs.map(\.afterDelete)).map { "  after delete:  \($0)" }
            lines += describe(runs.map(\.afterRelease)).map { "  after release: \($0)" }
            lines.append("  other model's row survived in \(kept) of \(runs.count)")
            lines.append("  history entries left: \(runs.map(\.history))")
            lines += runs.flatMap(\.problems).map { "  problem: \($0)" }
            print(lines.joined(separator: "\n"))
            if method == .vacuum {
                #expect(runs.allSatisfy { $0.problems.isEmpty })
                #expect(kept == runs.count)
                let files = runs.flatMap { $0.afterDelete + $0.afterRelease }
                #expect(files.allSatisfy { $0.found.isEmpty })
            }
        }
    }

    /// A reader keeps the old pages in the `-wal` file. The truncation must then fail with an
    /// error, not leave the text behind in silence, and work once the reader is gone.
    @Test func anOpenReaderMakesTheTruncationThrow() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let container = try open(folder)
        let store = ExperimentStore(modelContainer: container)
        let marks = try await save(version: 1, in: store)
        let file = folder.appending(path: "test.store")

        var reader: OpaquePointer?
        #expect(sqlite3_open_v2(file.path, &reader, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
        defer { sqlite3_close(reader) }
        #expect(
            sqlite3_exec(reader, "BEGIN; SELECT * FROM sqlite_master", nil, nil, nil) == SQLITE_OK)

        try await store.deleteRows()
        try await store.deleteHistory()
        do {
            try vacuumAndTruncate(file)
            Issue.record("It didn't throw")
        } catch let failure as SQLiteFailure {
            print("RESULT open reader: \(failure)")
            #expect(failure.code == SQLITE_BUSY)
        }
        let whileReading = try ByteSearch.traces(of: marks, under: folder)
        #expect(whileReading.contains { !$0.found.isEmpty })

        #expect(sqlite3_exec(reader, "COMMIT", nil, nil, nil) == SQLITE_OK)
        try vacuumAndTruncate(file)
        let afterwards = try ByteSearch.traces(of: marks, under: folder)
        #expect(afterwards.allSatisfy { $0.found.isEmpty })
        let left = try await store.shorts()
        #expect(left.isEmpty)
    }
}

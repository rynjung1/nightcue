import Foundation
import SwiftData

/// The SwiftData store in its folder. All stores share it; each has its own model.
actor StoreFile {
    /// Clean-ups run one at a time in the whole process. If the same folder is open twice, one
    /// clean-up could otherwise remove the mark that belongs to the other.
    private static let turns = Turns()

    /// One write runs at a time in the whole process, from its first read to its save. So two
    /// openings of a folder can't make two rows with one id. Nor can their saves collide, which Core
    /// Data may answer by ending the app. Another process must never open the store.
    private static let writing = NSLock()

    private let container: ModelContainer
    private let database: URL
    private let mark: URL
    private let patience: Duration

    private init(container: ModelContainer, folder: URL, patience: Duration) {
        self.container = container
        database = Self.database(in: folder)
        mark = Self.mark(in: folder)
        self.patience = patience
    }

    /// The SQLite file.
    static func database(in folder: URL) -> URL { folder.appending(path: "nightcue.store") }

    /// An empty file that is there while a clean-up is due.
    static func mark(in folder: URL) -> URL { folder.appending(path: "clean-up-due") }

    /// Opens the store, and finishes a clean-up that is due.
    ///
    /// - Parameter patience: How long `deleteAll` keeps trying. Opening tries for at most a second.
    static func open(_ folder: URL, patience: Duration = .seconds(3)) async throws -> StoreFile {
        try attempt(.makeFolder) {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try attempt(.excludeFromBackup) {
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var marked = folder
            try marked.setResourceValues(values)
        }
        let container = try attempt(.open) {
            try ModelContainer(
                for: SubjectRecord.self,
                configurations: ModelConfiguration(
                    url: database(in: folder), cloudKitDatabase: .none))
        }
        let file = StoreFile(container: container, folder: folder, patience: patience)
        if await file.isCleanUpDue {
            // It stays due if this fails, and the store can be used all the same.
            try? await turns.run {
                guard await file.isCleanUpDue else { return }
                try await file.cleanUp(until: .now + min(patience, .seconds(1)))
            }
        }
        return file
    }

    /// Reads with a new context, so that nothing old is held in memory.
    func read<Value: Sendable>(_ work: (ModelContext) throws -> Value) throws -> Value {
        try Self.attempt(.read) { try work(ModelContext(container)) }
    }

    /// Changes the store in one save. If it throws, nothing was changed, and nothing is left in a
    /// context for a later save to write.
    func write(_ work: (ModelContext) throws -> Void) throws {
        try Self.attempt(.write) {
            try Self.writing.withLock {
                let context = ModelContext(container)
                context.autosaveEnabled = false
                try work(context)
                try context.save()
            }
        }
    }

    /// Deletes every row of one model, and then removes their text from the files.
    ///
    /// The rows are deleted once, not again with each try of the clean-up: what is saved in the
    /// meantime stays.
    func deleteAll<Model: PersistentModel>(_ model: Model.Type) async throws {
        try await Self.turns.run {
            let deadline = ContinuousClock.now + self.patience
            try await self.noteCleanUpDue()
            try await Self.retry(until: deadline) { try await self.deleteRows(of: model) }
            try await self.cleanUp(until: deadline)
        }
    }

    // MARK: The steps of deleteAll

    var isCleanUpDue: Bool { FileManager.default.fileExists(atPath: mark.path) }

    /// Written and synced before the first row goes, so that a clean-up which is cut short is known
    /// at the next opening.
    func noteCleanUpDue() throws {
        try Self.attempt(.noteCleanUp) {
            try Data().write(to: mark)
            let handle = try FileHandle(forWritingTo: mark)
            defer { try? handle.close() }
            try handle.synchronize()
        }
    }

    func deleteRows<Model: PersistentModel>(of model: Model.Type) throws {
        try write { context in
            for row in try context.fetch(FetchDescriptor<Model>()) { context.delete(row) }
        }
    }

    private func cleanUp(until deadline: ContinuousClock.Instant) async throws {
        try await Self.retry(until: deadline) { try await self.removeDeletedText() }
        // Only now. If the mark can't be removed, the next opening cleans once more, which is harmless.
        try? FileManager.default.removeItem(at: mark)
    }

    private func removeDeletedText() throws {
        try Self.attempt(.cleanUp) {
            try Self.writing.withLock {
                let context = ModelContext(container)
                let all = HistoryDescriptor<DefaultHistoryTransaction>()
                try context.deleteHistory(all)
                guard try context.fetchHistory(all).isEmpty else {
                    throw NightcueStoresError(.cleanUp, code: 0)
                }
                try vacuumAndTruncate(database.path)
            }
        }
    }

    // MARK: Errors

    private static func attempt<Value>(
        _ step: NightcueStoresError.Step, _ work: () throws -> Value
    ) throws -> Value {
        do { return try work() } catch { throw NightcueStoresError(step, error) }
    }

    /// Tries at least once, then again until the deadline has passed.
    private static func retry(
        until deadline: ContinuousClock.Instant, _ work: @Sendable () async throws -> Void
    ) async throws {
        while true {
            do { return try await work() } catch {
                guard ContinuousClock.now < deadline else { throw error }
                try await Task.sleep(for: .milliseconds(50))
            }
        }
    }
}

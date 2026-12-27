import Foundation
import NightcueCore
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

    /// Every model in the store. The container is made from this list, and a test checks that every
    /// field is `Data`, so that Core Data can't log what is in it.
    static var models: [any PersistentModel.Type] {
        [SubjectRecord.self, SessionRecord.self, NightRecord.self, ScoreRecord.self]
    }

    /// Whether a clean-up was due when this opening began, also if it is done by now.
    nonisolated let wasCleanUpDue: Bool

    private let container: ModelContainer
    private let folder: StoreFolder
    private let patience: Duration

    private init(
        container: ModelContainer, folder: StoreFolder, wasCleanUpDue: Bool, patience: Duration
    ) {
        self.container = container
        self.folder = folder
        self.wasCleanUpDue = wasCleanUpDue
        self.patience = patience
    }

    /// Opens the store. First it finishes an erasing that is due, then a clean-up.
    ///
    /// - Parameter patience: How long a deletion keeps trying. Opening tries for at most a second.
    static func open(
        _ url: URL, patience: Duration = .seconds(3), steps: FileSteps = FileSteps()
    ) async throws -> StoreFile {
        let folder = StoreFolder(url: url, steps: steps)
        let wasCleanUpDue = folder.has(.cleanUp)
        try attempt(.makeFolder) {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        // If this fails the store must stay closed: what is saved now would be erased next time.
        if try attempt(.open, { try folder.isEraseDue() }) {
            try await erase(folder, isDue: true)
        }
        try attempt(.excludeFromBackup) {
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var marked = url
            try marked.setResourceValues(values)
        }
        let container = try attempt(.open) {
            try Openings.shared.open(folder) {
                // Looked at again, now that nothing can be erased until the store is open.
                guard try !folder.isEraseDue() else { throw NightcueStoresError(.erase, code: 0) }
                return try ModelContainer(
                    for: Schema(models),
                    configurations: ModelConfiguration(
                        url: folder.database, cloudKitDatabase: .none))
            }
        }
        let file = StoreFile(
            container: container, folder: folder, wasCleanUpDue: wasCleanUpDue, patience: patience)
        if await file.isCleanUpDue {
            // It stays due if this fails, and the store can be used all the same.
            try? await turns.run {
                guard await file.isCleanUpDue else { return }
                try await file.cleanUp(until: .now + min(patience, .seconds(1)))
            }
        }
        // Only to save space, so a failure is no reason to stay closed. The next opening tries again.
        try? await file.forgetChanges()
        return file
    }

    /// Removes the store in the folder without opening it. Throws, and changes nothing, while the
    /// folder is open in this process.
    ///
    /// - Parameter isDue: Whether this finishes an earlier erasing. If another opening has finished
    ///   it by the time it is this one's turn, nothing is left to do, and a new store may be open.
    static func erase(_ folder: StoreFolder, isDue: Bool = false) async throws {
        // An opening that was just let go may need a moment to close, and SQLite a little longer:
        // it must not lose its files while it works on them.
        let deadline = ContinuousClock.now + .milliseconds(500)
        while true {
            let isDone = try attempt(.erase) {
                try Openings.shared.whileNothingOpens(folder) { isOpen in
                    if try !folder.isEraseDue() {
                        guard try !isDue && !folder.storeFiles().isEmpty else { return true }
                    }
                    guard !isOpen && !isInUse(folder.database.path) else { return false }
                    try folder.eraseStore()
                    return true
                }
            }
            if isDone { return }
            guard ContinuousClock.now < deadline else {
                throw NightcueStoresError(.stillOpen, code: 0)
            }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    /// Reads with a new context, so that nothing old is held in memory.
    func read<Value: Sendable>(_ work: (ModelContext) throws -> Value) throws -> Value {
        try Self.attempt(.read) { try work(ModelContext(container)) }
    }

    /// Changes the store in one save. If it throws, nothing was changed, and nothing is left in a
    /// context for a later save to write.
    @discardableResult
    func write<Value: Sendable>(_ work: (ModelContext) throws -> Value) throws -> Value {
        try Self.attempt(.write) {
            try Self.writing.withLock {
                let context = ModelContext(container)
                context.autosaveEnabled = false
                do {
                    let value = try work(context)
                    try context.save()
                    return value
                } catch {
                    // Without this, SwiftData keeps the store open for good once a later save
                    // succeeds, and it couldn't be erased before the app starts again.
                    context.rollback()
                    throw error
                }
            }
        }
    }

    /// Deletes SwiftData's record of past changes. Nothing here reads it, and with a night saved once
    /// a minute it would grow for as long as the app is used. This is not a clean-up: text of deleted
    /// rows can still be in the files, so it leaves the mark alone.
    private func forgetChanges() throws {
        try Self.attempt(.write) {
            try Self.writing.withLock {
                try ModelContext(container).deleteHistory(
                    HistoryDescriptor<DefaultHistoryTransaction>())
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

    /// Deletes one damaged entry, if it is still as it was found, and then removes its text from the
    /// files. A call that deletes nothing leaves the mark for the clean-up as it was.
    func delete(_ entry: DamagedEntry) async throws {
        try await Self.turns.run {
            let deadline = ContinuousClock.now + self.patience
            // Before the mark: most calls that have nothing to delete end here.
            guard try await self.isThere(entry) else { return }
            let wasDue = await self.isCleanUpDue
            do {
                // If this fails, half of a mark may be there.
                try await self.noteCleanUpDue()
                guard try await self.deleteRow(of: entry) else {
                    if !wasDue { await self.forgetCleanUp() }
                    return
                }
            } catch {
                // Only if the row is there for sure: else its text may be left without a mark.
                if !wasDue, await self.isStored(entry) { await self.forgetCleanUp() }
                throw error
            }
            try await self.cleanUp(until: deadline)
        }
    }

    // MARK: The steps of a deletion

    var isCleanUpDue: Bool { folder.has(.cleanUp) }

    /// Written and synced before the first row goes, so that a clean-up which is cut short is known
    /// at the next opening.
    func noteCleanUpDue() throws {
        try Self.attempt(.noteCleanUp) { try folder.write(.cleanUp) }
    }

    func deleteRows<Model: PersistentModel>(of model: Model.Type) throws {
        try write { context in
            for row in try context.fetch(FetchDescriptor<Model>()) { context.delete(row) }
        }
    }

    /// Whether the entry can be deleted: false if it is gone. Throws if it was changed.
    private func isThere(_ entry: DamagedEntry) throws -> Bool {
        try read { try $0.row(of: entry) != nil }
    }

    /// Whether the row is there, changed or not. False if nobody can say.
    private func isStored(_ entry: DamagedEntry) -> Bool {
        do { return try isThere(entry) } catch let error as NightcueStoresError {
            return error.step == .entryChanged
        } catch { return false }
    }

    /// Looks again in the same write, so that nothing can be saved in between. False if it is gone.
    func deleteRow(of entry: DamagedEntry) throws -> Bool {
        try write { context in
            guard let row = try context.row(of: entry) else { return false }
            context.delete(row)
            return true
        }
    }

    /// For a mark whose deletion didn't happen. If it can't be removed, the next opening cleans once
    /// more, which is harmless.
    private func forgetCleanUp() { try? folder.remove(.cleanUp) }

    private func cleanUp(until deadline: ContinuousClock.Instant) async throws {
        try await Self.retry(until: deadline) { try await self.removeDeletedText() }
        // Only now.
        forgetCleanUp()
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
                try vacuumAndTruncate(folder.database.path)
            }
        }
    }

    // MARK: Errors

    /// Turns any other error into ours. One of ours passes as it is, as it knows its step better.
    /// So does a `StoreError`: the contract promises it to the caller.
    static func attempt<Value>(
        _ step: NightcueStoresError.Step, _ work: () throws -> Value
    ) throws -> Value {
        do {
            return try work()
        } catch let error as NightcueStoresError {
            throw error
        } catch let error as StoreError {
            throw error
        } catch {
            throw NightcueStoresError(step, error)
        }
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

import Foundation
import SwiftData

/// The steps on the disk that the marks and the erasing are made of. A test can let one fail.
struct FileSteps: Sendable {
    /// Makes an empty file.
    var create: @Sendable (URL) throws -> Void = { try Data().write(to: $0) }
    /// Removes a file, or a folder with all that is in it.
    var remove: @Sendable (URL) throws -> Void = { try FileManager.default.removeItem(at: $0) }
    /// Waits until a file, or the list of files in a folder, is on the disk.
    var sync: @Sendable (URL) throws -> Void = { try fullSync($0) }

    /// A plain `fsync` may leave it in the drive's own memory, where the order can change
    /// (`man fsync`), so that is only for a file system that has nothing better.
    private static func fullSync(_ url: URL) throws {
        let file = open(url.path, O_RDONLY)
        guard file >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        defer { close(file) }
        guard fcntl(file, F_FULLFSYNC) != -1 || fsync(file) == 0 else {
            throw POSIXError(.init(rawValue: errno) ?? .EIO)
        }
    }
}

/// The files of a store in its folder: their names, the marks, and removing them all.
struct StoreFolder: Sendable {
    let url: URL
    var steps = FileSteps()

    /// The SQLite file. Its side files have the same name with an ending.
    var database: URL { url.appending(path: "nightcue.store") }

    /// Empty files. Each is there while something is due that Ryan asked for.
    enum Mark: String {
        /// The text of deleted rows may still be in the files.
        case cleanUp = "clean-up-due"
        /// The whole store has to go. It must not be used before that is done.
        case erase = "erase-due"
    }

    func has(_ mark: Mark) -> Bool {
        FileManager.default.fileExists(atPath: url.appending(path: mark.rawValue).path)
    }

    /// Returns only once the mark is on the disk, so that it is there if the app is killed next.
    func write(_ mark: Mark) throws {
        let file = url.appending(path: mark.rawValue)
        try steps.create(file)
        try steps.sync(file)
        try steps.sync(url)
    }

    func remove(_ mark: Mark) throws {
        try steps.remove(url.appending(path: mark.rawValue))
    }

    /// Whether an erasing was cut short: its mark is there, or files of a store without the main one.
    /// SQLite makes the main file first, so a new store never looks like that. While another opening
    /// makes one, this may still be wrong, so ask again when nothing can open.
    func isEraseDue() throws -> Bool {
        if has(.erase) { return true }
        // From the list, as asking for the main file alone can't tell "not there" from an error.
        let files = try storeFiles()
        return !files.isEmpty && !files.contains(where: isDatabase)
    }

    private func isDatabase(_ file: URL) -> Bool {
        file.lastPathComponent == database.lastPathComponent
    }

    /// Everything the store makes in the folder, except the mark for erasing. Anything else in the
    /// folder is not ours, so a wrong folder loses nothing.
    func storeFiles() throws -> [URL] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: url.path)
            .filter {
                $0.hasPrefix("nightcue.store") || $0.hasPrefix(".nightcue")
                    || $0 == Mark.cleanUp.rawValue
            }
            .map { url.appending(path: $0) }
    }

    /// Removes the store. If it is cut short, `isEraseDue` is true and the next opening goes on.
    func eraseStore() throws {
        let wasMarked = has(.erase)
        do {
            try write(.erase)
        } catch {
            // Half a mark must not stay: if nothing can be removed either, the store has to live.
            if !wasMarked { try? remove(.erase) }
            try removeWithoutMark()
        }
        for file in try storeFiles() { try steps.remove(file) }
        try steps.sync(url)
        guard has(.erase) else { return }
        try remove(.erase)
        // Else the mark could come back when the power goes, and take a new store with it.
        try steps.sync(url)
    }

    /// For a full phone, where not even an empty file can be made. Without the main file the others
    /// are the mark, so it goes first, and for good, before any other.
    private func removeWithoutMark() throws {
        let files = try storeFiles()
        if let main = files.first(where: isDatabase) { try steps.remove(main) }
        try steps.sync(url)
        // The `-wal` file can hold all that was saved, so no other file may be the last sign of it.
        let side = database.lastPathComponent + "-wal"
        let rest = files.filter { !isDatabase($0) }
        for file in rest where file.lastPathComponent != side { try steps.remove(file) }
        for file in rest where file.lastPathComponent == side { try steps.remove(file) }
    }
}

/// Knows which folders are open in this process, so that an open store is never erased.
final class Openings: @unchecked Sendable {
    static let shared = Openings()

    private struct Opening {
        /// The folder's resolved path.
        let folder: String
        weak var container: ModelContainer?
    }

    /// Guards `all`, and is held while a store is opened or erased.
    private let lock = NSLock()
    private var all: [Opening] = []

    /// Opens a container and remembers it for as long as anything holds it. No store is erased
    /// meanwhile.
    func open(
        _ folder: StoreFolder, _ make: () throws -> ModelContainer
    ) throws -> ModelContainer {
        try lock.withLock {
            let container = try make()
            guard let path = Self.resolvedPath(folder.url) else {
                throw NightcueStoresError(.open, code: Int(errno))
            }
            all.removeAll { $0.container == nil }
            all.append(Opening(folder: path, container: container))
            return container
        }
    }

    /// Runs `work`, told whether the folder is open now, with no opening and no erasing meanwhile.
    func whileNothingOpens<Value>(
        _ folder: StoreFolder, _ work: (_ isOpen: Bool) throws -> Value
    ) rethrows -> Value {
        try lock.withLock {
            let path = Self.resolvedPath(folder.url)
            return try work(all.contains { $0.folder == path && $0.container != nil })
        }
    }

    /// The one path of a folder, without links or `..`. Nil if there is no such folder.
    private static func resolvedPath(_ url: URL) -> String? {
        guard let path = realpath(url.path, nil) else { return nil }
        defer { free(path) }
        return String(cString: path)
    }
}

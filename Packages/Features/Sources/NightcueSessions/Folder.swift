import Foundation
import SwiftData

/// The files of a store in its folder: their names, the marks, and removing them all.
struct StoreFolder: Sendable {
    let url: URL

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
        try Data().write(to: file)
        try Self.sync(file)
        try Self.sync(url)
    }

    func remove(_ mark: Mark) throws {
        try FileManager.default.removeItem(at: url.appending(path: mark.rawValue))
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

    /// Removes the store. If it is cut short, the mark is still there and the next opening goes on.
    func eraseStore() throws {
        try write(.erase)
        for file in try storeFiles() { try FileManager.default.removeItem(at: file) }
        try Self.sync(url)
        try remove(.erase)
        // Else the mark could come back when the power goes, and take a new store with it.
        try Self.sync(url)
    }

    /// Waits until a file, or the list of files in a folder, is on the disk. A plain `fsync` may
    /// leave it in the drive's own memory, where the order can change (`man fsync`), so that is only
    /// for a file system that has nothing better.
    private static func sync(_ url: URL) throws {
        let file = open(url.path, O_RDONLY)
        guard file >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        defer { close(file) }
        guard fcntl(file, F_FULLFSYNC) != -1 || fsync(file) == 0 else {
            throw POSIXError(.init(rawValue: errno) ?? .EIO)
        }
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

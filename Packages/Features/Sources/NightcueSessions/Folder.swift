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
    }

    /// Waits until a file, or the list of files in a folder, is on the disk.
    private static func sync(_ url: URL) throws {
        let file = open(url.path, O_RDONLY)
        guard file >= 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        defer { close(file) }
        guard fsync(file) == 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
    }
}

/// Knows which folders are open in this process, so that an open store is never erased.
final class Openings: @unchecked Sendable {
    static let shared = Openings()

    /// A folder's number in the file system. Paths won't do: one folder can have several.
    private struct FolderID: Equatable {
        let device: dev_t
        let node: ino_t

        init?(_ url: URL) {
            var info = stat()
            guard stat(url.path, &info) == 0 else { return nil }
            device = info.st_dev
            node = info.st_ino
        }
    }

    private struct Opening {
        let folder: FolderID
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
            guard let id = FolderID(folder.url) else {
                throw NightcueStoresError(.open, code: Int(errno))
            }
            all.removeAll { $0.container == nil }
            all.append(Opening(folder: id, container: container))
            return container
        }
    }

    /// Runs `work`, told whether the folder is open now, with no opening and no erasing meanwhile.
    func whileNothingOpens<Value>(
        _ folder: StoreFolder, _ work: (_ isOpen: Bool) throws -> Value
    ) rethrows -> Value {
        try lock.withLock {
            let id = FolderID(folder.url)
            return try work(all.contains { $0.folder == id && $0.container != nil })
        }
    }
}

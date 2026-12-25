import Foundation

/// Where the app's data lies in its folder, and the mark of a deletion that isn't finished.
struct AppFiles: Sendable {
    /// The folder of the store, for nothing else.
    let store: URL
    /// The file that remembers the last sleep. Its folder is its own, and may also hold what is left of a write that
    /// was cut short.
    let sleep: URL
    private let folder: URL
    private let mark: URL

    init(folder: URL) {
        self.folder = folder
        store = folder.appending(path: "store", directoryHint: .isDirectory)
        sleep = folder.appending(path: "sleep/sleep.json", directoryHint: .notDirectory)
        mark = folder.appending(path: "deletion-due", directoryHint: .notDirectory)
    }

    var hasMark: Bool { FileManager.default.fileExists(atPath: mark.path) }

    /// Returns once the mark is on the disk.
    func writeMark() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: mark)
        try sync()
    }

    /// Returns once the mark is gone from the disk, and everything that was removed before it.
    func removeMark() throws {
        // Else the files could be back without the mark if the power goes now.
        try sync()
        try remove(mark)
        // Else the mark could come back, and the next opening would delete what was saved since.
        try sync()
    }

    /// Removes the whole folder of the sleep file.
    func removeSleep() throws { try remove(sleep.deletingLastPathComponent()) }

    /// The same, and returns once that is on the disk. Throws if the folder stays, also an empty one, but what could be
    /// removed is gone from the disk then too.
    func removeSleepForGood() throws {
        let result = Result { try removeSleep() }
        try sync()
        try result.get()
    }

    private func remove(_ url: URL) throws {
        do {
            try FileManager.default.removeItem(at: url)
        } catch CocoaError.fileNoSuchFile {
            // Gone already.
        }
    }

    /// Waits until the list of files in the folder is on the disk.
    private func sync() throws {
        let file = Darwin.open(folder.path, O_RDONLY)
        guard file >= 0 else {
            // Without a folder nothing is left.
            if errno == ENOENT { return }
            throw POSIXError(.init(rawValue: errno) ?? .EIO)
        }
        defer { close(file) }
        // As in ws1's store: a plain `fsync` may leave it in the drive's own memory (`man fsync`).
        guard fcntl(file, F_FULLFSYNC) != -1 || fsync(file) == 0 else {
            throw POSIXError(.init(rawValue: errno) ?? .EIO)
        }
    }
}

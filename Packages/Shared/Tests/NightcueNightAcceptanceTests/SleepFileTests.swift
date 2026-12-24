import Foundation
import NightcueNight
import Testing

// Task 12a. The last sleep in a file. The coordinator's own tests say what it is used for.

/// Made anew for each test, and removed with it.
private final class Folder {
    let url = FileManager.default.temporaryDirectory.appending(path: "nightcue-\(UUID())")
    var file: URL { url.appending(path: "inside/sleep.json") }
    deinit { try? FileManager.default.removeItem(at: url) }

    var names: [String] {
        (try? FileManager.default.subpathsOfDirectory(atPath: url.path)) ?? []
    }
}

private func sleep(_ seconds: Double) -> SleepStart {
    let day = Date(timeIntervalSinceReferenceDate: 771_000_000)
    // A third of a second has no exact decimal form.
    return SleepStart(
        night: day, start: day + seconds + 1.0 / 3, dayStart: day - 50_400, dayEnd: day + 36_000)
}

@Test func withoutAFileNothingIsRemembered() async throws {
    let folder = Folder()
    #expect(try await SleepMemory(file: folder.file).load() == nil)
    #expect(folder.names.isEmpty, "reading writes nothing")
}

/// Another memory for the same file, as after a new start of the app.
@Test func theLastSleepComesBackExactly() async throws {
    let folder = Folder()
    for one in [sleep(0), sleep(3_600), SleepStart(night: sleep(1).night, start: sleep(1).start)] {
        try await SleepMemory(file: folder.file).save(one)
        #expect(try await SleepMemory(file: folder.file).load() == one)
    }
    #expect(folder.names.sorted() == ["inside", "inside/sleep.json"], "nothing is left beside it")
}

/// "Nothing was saved" and "can't be read" are two things.
@Test func aDamagedFileThrowsAndCanBeReplaced() async throws {
    let folder = Folder()
    let memory = SleepMemory(file: folder.file)
    try await memory.save(sleep(0))
    try Data("{".utf8).write(to: folder.file)
    await #expect(throws: (any Error).self) { try await memory.load() }
    try await memory.save(sleep(60))
    #expect(try await memory.load() == sleep(60))
}

@Test func aSaveThatFailsThrows() async throws {
    let folder = Folder()
    // A file where the folder should be.
    try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)
    try Data().write(to: folder.url.appending(path: "inside"))
    await #expect(throws: (any Error).self) {
        try await SleepMemory(file: folder.file).save(sleep(0))
    }
}

/// `startNight` may be cancelled after the night has begun.
@Test func aCancelledTaskStillSaves() async throws {
    let folder = Folder()
    let file = folder.file
    let saving = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        try await SleepMemory(file: file).save(sleep(0))
    }
    try await saving.value
    #expect(try await SleepMemory(file: file).load() == sleep(0))
}

#if canImport(Darwin)
/// The folder is marked, and with it everything in it: also a file that is being written.
private func isLeftOutOfBackups(_ folder: URL) throws -> Bool {
    // A new URL each time, as a URL remembers the values it has read.
    let fresh = URL(filePath: folder.path)
    return try fresh.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
        ?? false
}

@Test func theFolderIsLeftOutOfBackups() async throws {
    let folder = Folder()
    let inside = folder.file.deletingLastPathComponent()
    // It may be there already, without the mark.
    try FileManager.default.createDirectory(at: inside, withIntermediateDirectories: true)
    for number in 0..<2 {
        try await SleepMemory(file: folder.file).save(sleep(Double(number)))
        #expect(try isLeftOutOfBackups(inside))
    }
    #expect(try !isLeftOutOfBackups(folder.url), "only its own folder")
}

/// The other way round, a mark that fails would leave the time of a sleep to the next backup.
@Test func theMarkComesBeforeTheFile() async throws {
    let folder = Folder()
    // A folder in the file's place, so that it can't be written.
    try FileManager.default.createDirectory(
        at: folder.file.appending(path: "more"), withIntermediateDirectories: true)
    await #expect(throws: (any Error).self) {
        try await SleepMemory(file: folder.file).save(sleep(0))
    }
    #expect(try isLeftOutOfBackups(folder.file.deletingLastPathComponent()))
}
#endif

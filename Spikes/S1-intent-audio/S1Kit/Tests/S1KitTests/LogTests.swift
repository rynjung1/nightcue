import Foundation
import Testing

@testable import S1Kit

@MainActor
struct LogTests {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)

    @Test func eventsSurviveANewProcess() {
        let log = EventLog(folder: folder)
        log.add(.launched)
        log.add(.failed(.activate, code: 561_015_905))
        #expect(log.unsaved == 0)
        #expect(EventLog(folder: folder).entries == log.entries)
    }

    @Test func aLineCutShortSpoilsOnlyItself() throws {
        let log = EventLog(folder: folder)
        log.add(.interruptionEnded)
        let handle = try FileHandle(forWritingTo: log.file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("\n{\"time\":1".utf8))
        try handle.close()
        log.add(.alreadyPlaying)
        #expect(
            EventLog(folder: folder).entries.map(\.event) == [.interruptionEnded, .alreadyPlaying])
    }

    @Test func folderIsLeftOutOfBackupsAlsoAfterADelete() throws {
        let log = EventLog(folder: folder)
        log.add(.alreadyPlaying)
        try log.deleteAll()
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        #expect(log.entries.isEmpty)
        log.add(.interruptionEnded)
        let values = try URL(filePath: folder.path).resourceValues(forKeys: [
            .isExcludedFromBackupKey
        ])
        #expect(values.isExcludedFromBackup == true)
        #expect(EventLog(folder: folder).entries.count == 1)
    }

    @Test func aFailedWriteWaitsForTheNext() throws {
        // A file where the folder should be makes every write fail.
        try Data().write(to: folder)
        let log = EventLog(folder: folder)
        log.add(.alreadyPlaying)
        #expect(log.unsaved == 1)
        try FileManager.default.removeItem(at: folder)
        log.add(.interruptionEnded)
        #expect(log.unsaved == 0)
        #expect(
            EventLog(folder: folder).entries.map(\.event) == [.alreadyPlaying, .interruptionEnded])
    }
}

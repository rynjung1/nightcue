import Foundation
import NightcueCore
import NightcueSessions
import NightcueTestSupport
import Testing

private func subject(_ name: String, id: SubjectID = UUID()) -> Subject {
    Subject(
        id: id, name: name, signatureID: SignatureID(rawValue: "sig-01"),
        studyApps: [.googleDocs, .paper],
        schedule: [WeeklySlot(weekday: 2, startMinute: 600, endMinute: 650)])
}

@Suite(.serialized) struct SubjectStoreAcceptanceTests {
    @Test func followsTheContract() async throws {
        let violations = await SubjectStoreConformance.run {
            try await NightcueStores(folder: newFolder()).subjects
        }
        #expect(violations.isEmpty, "\(violations)")
    }

    @Test func subjectsAreThereAfterOpeningAgain() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let saved = [subject("One"), subject("Two")]
        do {
            let store = try await NightcueStores(folder: folder).subjects
            for one in saved { try await store.save(one) }
        }
        let found = try await NightcueStores(folder: folder).subjects.all()
        #expect(found.count == 2)
        #expect(Set(found) == Set(saved))
    }

    // MARK: Backups

    @Test func theFolderIsLeftOutOfBackupsAtEveryOpening() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        for _ in 0..<2 {
            let store = try await NightcueStores(folder: folder).subjects
            try await store.save(subject("One"))
            // A new URL each time, as a URL remembers the values it has read.
            var fresh = URL(filePath: folder.path)
            let values = try fresh.resourceValues(forKeys: [.isExcludedFromBackupKey])
            #expect(values.isExcludedFromBackup == true)
            // As if a file operation had reset it before the next launch.
            var reset = URLResourceValues()
            reset.isExcludedFromBackup = false
            try fresh.setResourceValues(reset)
        }
    }

    // MARK: Deleting everything

    @Test func deletingAllLeavesNoNameInAnyFile() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let (first, second, renamed) = (unusualName(), unusualName(), unusualName())
        let id = UUID()
        do {
            // An earlier run, so that names are in the main file and not only in the side file.
            let store = try await NightcueStores(folder: folder).subjects
            try await store.save(subject(first, id: id))
            try await store.save(subject(second))
        }
        let store = try await NightcueStores(folder: folder).subjects
        try await store.save(subject(renamed, id: id))
        for name in [second, renamed] {
            let holding = try files(holding: name, under: folder)
            #expect(!holding.isEmpty, "The search doesn't find a name that is there")
        }

        try await store.deleteAll()
        for name in [first, second, renamed] {
            let holding = try files(holding: name, under: folder)
            #expect(holding.isEmpty, "Still in \(holding)")
        }

        // Usable in the same run, and after opening again.
        let next = subject("Next")
        try await store.save(next)
        #expect(try await store.all() == [next])
        #expect(try await NightcueStores(folder: folder).subjects.all() == [next])
    }

    @Test func deletingAllWhileOthersReadLeavesNoName() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let store = try await NightcueStores(folder: folder).subjects
        let names = (0..<20).map { _ in unusualName() }
        for name in names { try await store.save(subject(name)) }
        // A second opening of the same folder in this process, which has read the old names.
        let other = try await NightcueStores(folder: folder).subjects
        #expect(try await other.all().count == names.count)

        try await withThrowingTaskGroup(of: Void.self) { group in
            for reader in [store, other, store, other] {
                group.addTask { for _ in 0..<20 { _ = try await reader.all() } }
            }
            group.addTask { try await store.deleteAll() }
            try await group.waitForAll()
        }
        let next = subject("Next")
        try await other.save(next)
        #expect(try await store.all() == [next])
        for name in names {
            let holding = try files(holding: name, under: folder)
            #expect(holding.isEmpty, "Still in \(holding)")
        }
    }

    /// Stands for a clean-up cut short: the app killed halfway, or another reader in the way.
    @Test(.timeLimit(.minutes(1))) func anUnfinishedCleanUpIsReportedAndFinishedLater()
        async throws
    {
        let folder = newFolder()
        defer { remove(folder) }
        let name = unusualName()
        let reader: OpenReader
        do {
            let store = try await NightcueStores(folder: folder).subjects
            try await store.save(subject(name))
            reader = try OpenReader(try database(under: folder))
            do {
                try await store.deleteAll()
                Issue.record("deleteAll() reported success although the name can't be gone yet")
            } catch {
                #expect(!"\(error)".contains(name))
                #expect(!error.localizedDescription.contains(name))
            }
            #expect(try !files(holding: name, under: folder).isEmpty)
            #expect(try await store.all().isEmpty)
        }

        // Still in the way: the store opens and works, and the clean-up stays due.
        let next = subject("Next")
        do {
            let store = try await NightcueStores(folder: folder).subjects
            try await store.save(next)
            #expect(try await store.all() == [next])
        }
        reader.close()

        // No second deleteAll(): opening finishes it, and keeps what was saved since.
        let store = try await NightcueStores(folder: folder).subjects
        #expect(try await store.all() == [next])
        let holding = try files(holding: name, under: folder)
        #expect(holding.isEmpty, "Still in \(holding)")
    }

    @Test(.timeLimit(.minutes(1))) func deletingAllAgainAfterABlockedCleanUpFinishesIt()
        async throws
    {
        let folder = newFolder()
        defer { remove(folder) }
        let (name, later) = (unusualName(), unusualName())
        let store = try await NightcueStores(folder: folder).subjects
        try await store.save(subject(name))
        let reader = try OpenReader(try database(under: folder))
        await #expect(throws: (any Error).self) { try await store.deleteAll() }
        reader.close()

        // The same open store, without a relaunch, and with something saved since.
        try await store.save(subject(later))
        try await store.deleteAll()
        #expect(try await store.all().isEmpty)
        for old in [name, later] {
            let holding = try files(holding: old, under: folder)
            #expect(holding.isEmpty, "Still in \(holding)")
        }
        // Nothing is left due: what is saved now is there after opening again.
        let next = subject("Next")
        try await store.save(next)
        #expect(try await NightcueStores(folder: folder).subjects.all() == [next])
    }

    // MARK: A store that can't be opened

    @Test func aFolderThatCannotBeMadeThrows() async throws {
        let place = newFolder()
        defer { remove(place) }
        try FileManager.default.createDirectory(
            at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("a file where the folder should be".utf8).write(to: place)
        await #expect(throws: (any Error).self) { try await NightcueStores(folder: place) }
    }

    @Test func aDamagedStoreThrowsAndIsNotReplaced() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        do {
            let store = try await NightcueStores(folder: folder).subjects
            try await store.save(subject("One"))
        }
        let file = try database(under: folder)
        try await untilClosed(file)
        let damaged = Data(repeating: 0x5A, count: 40_000)
        try damaged.write(to: file)
        await #expect(throws: (any Error).self) { try await NightcueStores(folder: folder) }
        #expect(try Data(contentsOf: file) == damaged)
    }
}

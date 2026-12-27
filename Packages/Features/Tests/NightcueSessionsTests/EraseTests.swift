import Foundation
import NightcueCore
import Synchronization
import Testing

@testable import NightcueSessions

private func subject(_ name: String) -> Subject {
    Subject(
        id: UUID(), name: name, signatureID: SignatureID(rawValue: "sig-01"), studyApps: [],
        schedule: [])
}

private struct Refused: Error {}

/// Real steps on the disk, which are noted, and which fail as on a full phone.
private final class Disk: Sendable {
    private let done = Mutex<[String]>([])
    var log: [String] { done.withLock { $0 } }
    var removed: [String] {
        log.filter { $0.hasPrefix("remove ") }.map { String($0.dropFirst("remove ".count)) }
    }

    /// - Parameters:
    ///   - isFull: Whether no file can be made.
    ///   - removals: How many files can be removed before that fails too.
    func folder(_ url: URL, isFull: Bool = true, removals: Int = .max) -> StoreFolder {
        let real = FileSteps()
        @Sendable func note(_ step: String, _ file: URL) {
            let name =
                file.lastPathComponent == url.lastPathComponent
                ? "folder" : file.lastPathComponent
            done.withLock { $0.append("\(step) \(name)") }
        }
        return StoreFolder(
            url: url,
            steps: FileSteps(
                create: {
                    if isFull { throw Refused() }
                    try real.create($0)
                    note("create", $0)
                },
                remove: {
                    guard self.removed.count < removals else { throw Refused() }
                    try real.remove($0)
                    note("remove", $0)
                },
                sync: {
                    try real.sync($0)
                    note("sync", $0)
                }))
    }
}

/// Waits until SQLite has closed a store that was let go. Under load that can be a moment later, and
/// in that moment SQLite moves what is in the `-wal` file to the main file.
func waitUntilClosed(_ folder: URL) async throws {
    let database = StoreFolder(url: folder).database.path
    for _ in 0..<500 where isInUse(database) { try await Task.sleep(for: .milliseconds(10)) }
    try #require(!isInUse(database))
}

@Suite struct EraseTests {
    private let files = FileManager.default

    private func withFolder(_ test: (URL) async throws -> Void) async throws {
        let folder = files.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? files.removeItem(at: folder) }
        try await test(folder)
    }

    /// Saves a subject and closes the store again. Returns the `-wal` file as it was while open,
    /// which SQLite empties when the store is closed.
    @discardableResult
    private func save(_ mark: Mark, in folder: URL) async throws -> Data {
        func saveAndLetGo() async throws -> Data {
            let store = try await NightcueStores(folder: folder).subjects
            try await store.save(subject(mark.long))
            return try Data(contentsOf: sideFile(folder))
        }
        let side = try await saveAndLetGo()
        try await waitUntilClosed(folder)
        return side
    }

    private func sideFile(_ folder: URL) -> URL { folder.appending(path: "nightcue.store-wal") }

    private func isThere(_ mark: Mark, in folder: URL) throws -> Bool {
        try ByteSearch.traces(of: [mark], under: folder).contains { !$0.found.isEmpty }
    }

    /// The store is new and empty, and what is saved from now on stays.
    private func expectFreshStore(in folder: URL, without mark: Mark) async throws {
        let next = subject("Next")
        do {
            let store = try await NightcueStores(folder: folder).subjects
            #expect(try await store.all().isEmpty)
            #expect(try !isThere(mark, in: folder))
            #expect(!StoreFolder(url: folder).has(.erase))
            try await store.save(next)
        }
        #expect(try await NightcueStores(folder: folder).subjects.all() == [next])
    }

    // MARK: Cut short

    @Test func cutShortAfterTheMark() async throws {
        try await withFolder { folder in
            let mark = Mark("name")
            try await save(mark, in: folder)
            try StoreFolder(url: folder).write(.erase)
            #expect(try isThere(mark, in: folder))
            try await expectFreshStore(in: folder, without: mark)
        }
    }

    @Test func cutShortAfterTheMainFileAndBeforeTheSideFile() async throws {
        try await withFolder { folder in
            let mark = Mark("name")
            let side = try await save(mark, in: folder)
            try StoreFolder(url: folder).write(.erase)
            try files.removeItem(at: StoreFolder(url: folder).database)
            try side.write(to: sideFile(folder))
            #expect(try isThere(mark, in: folder))
            try await expectFreshStore(in: folder, without: mark)
        }
    }

    /// The first opening erases and keeps its new store open. The others must not be refused.
    @Test func severalOpeningsFindAnErasingThatIsDue() async throws {
        try await withFolder { folder in
            for _ in 0..<10 {
                let mark = Mark("name")
                try await save(mark, in: folder)
                try StoreFolder(url: folder).write(.erase)
                let opened = try await withThrowingTaskGroup(of: NightcueStores.self) { group in
                    for _ in 0..<4 {
                        group.addTask { try await NightcueStores(folder: folder) }
                    }
                    var opened: [NightcueStores] = []
                    for try await stores in group { opened.append(stores) }
                    return opened
                }
                for stores in opened { #expect(try await stores.subjects.all().isEmpty) }
                #expect(try !isThere(mark, in: folder))
            }
        }
    }

    @Test func anErasingThatCannotBeFinishedKeepsTheStoreClosed() async throws {
        try await withFolder { folder in
            let mark = Mark("name")
            try await save(mark, in: folder)
            try StoreFolder(url: folder).write(.erase)
            try files.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
            let error = await #expect(throws: NightcueStoresError.self) {
                try await NightcueStores(folder: folder)
            }
            #expect(error?.step == .erase)
            try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
            try await expectFreshStore(in: folder, without: mark)
        }
    }

    @Test func nothingIsRemovedIfTheFolderCannotBeChanged() async throws {
        try await withFolder { folder in
            let mark = Mark("name")
            try await save(mark, in: folder)
            try files.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
            let error = await #expect(throws: NightcueStoresError.self) {
                try await NightcueStores.erase(folder: folder)
            }
            #expect(error?.step == .erase)
            try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
            let found = try await NightcueStores(folder: folder).subjects.all()
            #expect(found.map(\.name) == [mark.long])
        }
    }

    // MARK: A full phone

    /// Every file that a store can have, with the name of the subject in the `-wal` file.
    private func saveWithAllFiles(_ mark: Mark, in folder: URL) async throws {
        let side = try await save(mark, in: folder)
        try side.write(to: sideFile(folder))
        try Data(mark.long.utf8).write(to: folder.appending(path: "nightcue.store-shm"))
        try Data().write(to: folder.appending(path: "clean-up-due"))
        #expect(try StoreFolder(url: folder).storeFiles().count >= 4)
    }

    @Test func withoutRoomForTheMarkTheMainFileIsIt() async throws {
        try await withFolder { folder in
            let mark = Mark("name")
            try await saveWithAllFiles(mark, in: folder)
            let count = try StoreFolder(url: folder).storeFiles().count
            let disk = Disk()
            try await StoreFile.erase(disk.folder(folder))
            #expect(Array(disk.log.prefix(2)) == ["remove nightcue.store", "sync folder"])
            #expect(Array(disk.log.suffix(2)) == ["remove nightcue.store-wal", "sync folder"])
            #expect(disk.removed.count == count)
            #expect(try files.contentsOfDirectory(atPath: folder.path).isEmpty)
            try await expectFreshStore(in: folder, without: mark)
        }
    }

    /// With room or still without, by an opening or by a second erasing.
    @Test func cutShortWithoutAMarkIsFinishedLater() async throws {
        for way in 0..<3 {
            var removals = 1
            while true {
                var wasCutShort = false
                try await withFolder { folder in
                    let mark = Mark("name")
                    try await saveWithAllFiles(mark, in: folder)
                    guard try StoreFolder(url: folder).storeFiles().count > removals else { return }
                    wasCutShort = true
                    let error = await #expect(throws: NightcueStoresError.self) {
                        try await StoreFile.erase(Disk().folder(folder, removals: removals))
                    }
                    #expect(error?.step == .erase)
                    #expect(try StoreFolder(url: folder).isEraseDue())
                    // Always the last to go. The look whether the store is in use has emptied it, so
                    // the name is written again.
                    #expect(files.fileExists(atPath: sideFile(folder).path))
                    try Data(mark.long.utf8).write(to: sideFile(folder))
                    if way > 0 {
                        try await StoreFile.erase(Disk().folder(folder, isFull: way == 1))
                        #expect(try files.contentsOfDirectory(atPath: folder.path).isEmpty)
                    }
                    try await expectFreshStore(in: folder, without: mark)
                }
                guard wasCutShort else { break }
                removals += 1
            }
            #expect(removals >= 4)
        }
    }

    @Test func ifNothingCanBeRemovedEitherTheStoreIsAsBefore() async throws {
        try await withFolder { folder in
            let mark = Mark("name")
            try await save(mark, in: folder)
            let before = try files.contentsOfDirectory(atPath: folder.path).sorted()
            let error = await #expect(throws: NightcueStoresError.self) {
                try await StoreFile.erase(Disk().folder(folder, removals: 0))
            }
            #expect(error?.step == .erase)
            #expect(try files.contentsOfDirectory(atPath: folder.path).sorted() == before)
            #expect(
                try await NightcueStores(folder: folder).subjects.all().map(\.name) == [mark.long])
        }
    }

    /// The main file may come back when the power goes, so nothing else may be gone by then.
    @Test func aSyncThatFailsAfterTheMainFileKeepsTheRest() async throws {
        try await withFolder { folder in
            let mark = Mark("name")
            try await saveWithAllFiles(mark, in: folder)
            var broken = Disk().folder(folder)
            broken.steps.sync = { _ in throw Refused() }
            let refusing = broken
            let error = await #expect(throws: NightcueStoresError.self) {
                try await StoreFile.erase(refusing)
            }
            #expect(error?.step == .erase)
            #expect(!files.fileExists(atPath: StoreFolder(url: folder).database.path))
            #expect(files.fileExists(atPath: sideFile(folder).path))
            #expect(try StoreFolder(url: folder).isEraseDue())
            try Data(mark.long.utf8).write(to: sideFile(folder))
            try await expectFreshStore(in: folder, without: mark)
        }
    }

    /// The mark was made, but it can't be known whether it is on the disk.
    @Test func halfAMarkDoesNotStay() async throws {
        try await withFolder { folder in
            let mark = Mark("name")
            try await save(mark, in: folder)
            var broken = StoreFolder(url: folder)
            broken.steps.sync = { _ in throw Refused() }
            broken.steps.remove = {
                guard $0.lastPathComponent == "erase-due" else { throw Refused() }
                try FileSteps().remove($0)
            }
            let refusing = broken
            await #expect(throws: NightcueStoresError.self) { try await StoreFile.erase(refusing) }
            #expect(!StoreFolder(url: folder).has(.erase))
            #expect(
                try await NightcueStores(folder: folder).subjects.all().map(\.name) == [mark.long])
        }
    }

    /// One that is due stays due, even if it can't be written again.
    @Test func anOldMarkStaysIfNothingCanBeRemoved() async throws {
        try await withFolder { folder in
            let mark = Mark("name")
            try await save(mark, in: folder)
            try StoreFolder(url: folder).write(.erase)
            await #expect(throws: NightcueStoresError.self) {
                try await StoreFile.erase(Disk().folder(folder, removals: 0))
            }
            #expect(StoreFolder(url: folder).has(.erase))
            try await StoreFile.erase(Disk().folder(folder))
            #expect(try files.contentsOfDirectory(atPath: folder.path).isEmpty)
        }
    }

    @Test func withRoomTheMarkComesFirstAndGoesLast() async throws {
        try await withFolder { folder in
            try await saveWithAllFiles(Mark("name"), in: folder)
            let inOrder = try StoreFolder(url: folder).storeFiles().map(\.lastPathComponent)
            let disk = Disk()
            try await StoreFile.erase(disk.folder(folder, isFull: false))
            #expect(
                disk.log == ["create erase-due", "sync erase-due", "sync folder"]
                    + inOrder.map { "remove \($0)" }
                    + ["sync folder", "remove erase-due", "sync folder"])
        }
    }

    /// The first opening finishes the erasing and keeps its new store. No other may take that for a
    /// rest, nor be refused.
    @Test func severalOpeningsFindARest() async throws {
        try await withFolder { folder in
            for _ in 0..<10 {
                let mark = Mark("name")
                try await saveWithAllFiles(mark, in: folder)
                try files.removeItem(at: StoreFolder(url: folder).database)
                let names = try await withThrowingTaskGroup(of: String.self) { group in
                    for number in 0..<4 {
                        group.addTask {
                            let store = try await NightcueStores(folder: folder).subjects
                            try await store.save(subject("Name \(number)"))
                            return "Name \(number)"
                        }
                    }
                    return try await group.reduce(into: Set<String>()) { $0.insert($1) }
                }
                let all = try await NightcueStores(folder: folder).subjects.all()
                #expect(Set(all.map(\.name)) == names)
                #expect(try !isThere(mark, in: folder))
                try await waitUntilClosed(folder)
                try await NightcueStores.erase(folder: folder)
            }
        }
    }

    // MARK: A healthy store

    @Test func anOpenStoreIsRefusedUnderAnotherPath() async throws {
        try await withFolder { folder in
            let link = files.temporaryDirectory.appending(path: UUID().uuidString)
            defer { try? files.removeItem(at: link) }
            // Only the subjects are kept: they need the store too.
            let store = try await NightcueStores(folder: folder).subjects
            try await store.save(subject("One"))
            try files.createSymbolicLink(at: link, withDestinationURL: folder)
            let detour = folder.appending(path: "../\(folder.lastPathComponent)")
            for path in [folder, link, detour] {
                let error = await #expect(throws: NightcueStoresError.self) {
                    try await NightcueStores.erase(folder: path)
                }
                #expect(error?.step == .stillOpen)
            }
            #expect(!StoreFolder(url: folder).has(.erase))
            #expect(try await store.all().map(\.name) == ["One"])
        }
    }

    @Test func aClosedStoreCanBeErasedAndOtherFilesStay() async throws {
        try await withFolder { folder in
            let mark = Mark("name")
            try await save(mark, in: folder)
            let other = folder.appending(path: "other")
            try Data("not ours".utf8).write(to: other)
            try await NightcueStores.erase(folder: folder)
            #expect(try files.contentsOfDirectory(atPath: folder.path) == ["other"])
            try await expectFreshStore(in: folder, without: mark)
        }
    }

    /// Whichever comes first, no opening ever works on a store that is being removed.
    @Test func openingAndErasingAtTheSameTime() async throws {
        try await withFolder { folder in
            var erased = 0
            for _ in 0..<20 {
                // Something to erase, so that an erasing of nothing doesn't count.
                let before = subject("Before")
                try await NightcueStores(folder: folder).subjects.save(before)
                let wasErased = try await withThrowingTaskGroup(of: Bool.self) { group in
                    group.addTask {
                        do {
                            try await NightcueStores.erase(folder: folder)
                            return true
                        } catch let error as NightcueStoresError {
                            #expect(error.step == .stillOpen)
                            return false
                        }
                    }
                    for number in 0..<3 {
                        group.addTask {
                            let store = try await NightcueStores(folder: folder).subjects
                            let one = subject("Name \(number)")
                            try await store.save(one)
                            let all = try await store.all()
                            #expect(all.contains(one))
                            return false
                        }
                    }
                    var wasErased = false
                    for try await result in group where result { wasErased = true }
                    return wasErased
                }
                let left = try await NightcueStores(folder: folder).subjects.all()
                #expect(left.contains(before) == !wasErased)
                if wasErased { erased += 1 }
            }
            #expect(erased > 0, "Not one erasing succeeded, so this test shows nothing")
        }
    }
}

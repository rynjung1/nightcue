import Foundation
import NightcueCore
import NightcueSessions
import Testing

/// What a deletion leaves that was cut short on a full phone: no mark, as there was no room for one,
/// and the main file is gone.
@Suite(.serialized) struct EraseCutShortAcceptanceTests {
    private func subject(_ name: String) -> Subject {
        Subject(
            id: UUID(), name: name, signatureID: SignatureID(rawValue: "sig-01"),
            studyApps: [.googleDocs], schedule: [])
    }

    /// A store that was used, without its main file. The name is still in a side file.
    private func leaveRest(in folder: URL, holding name: String) async throws {
        do {
            let stores = try await NightcueStores(folder: folder)
            try await stores.subjects.save(subject(name))
        }
        let main = try database(under: folder)
        try await untilClosed(main)
        try FileManager.default.removeItem(at: main)
        // Written here, as a closed store may have no side file, or one without the name.
        try Data((name + name).utf8).write(to: URL(filePath: main.path + "-wal"))
        #expect(try !files(holding: name, under: folder).isEmpty)
    }

    @Test func theNextOpeningFinishesIt() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let name = unusualName()
        try await leaveRest(in: folder, holding: name)
        let next = subject("Next")
        do {
            let store = try await NightcueStores(folder: folder).subjects
            #expect(try await store.all().isEmpty)
            #expect(try files(holding: name, under: folder).isEmpty)
            try await store.save(next)
        }
        #expect(try await NightcueStores(folder: folder).subjects.all() == [next])
    }

    /// The app calls it again before it opens anything.
    @Test func erasingAgainFinishesItToo() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let name = unusualName()
        try await leaveRest(in: folder, holding: name)
        try await NightcueStores.erase(folder: folder)
        #expect(try files(holding: name, under: folder).isEmpty)
        #expect(try files(under: folder).isEmpty)
        #expect(try await NightcueStores(folder: folder).subjects.all().isEmpty)
    }

    /// iOS can end the app while it makes a new store. The next opening works as if it were the first.
    @Test func aFirstOpeningThatWasCutShortIsNoProblem() async throws {
        let example = newFolder()
        defer { remove(example) }
        _ = try await NightcueStores(folder: example).subjects.all()
        let main = try database(under: example).lastPathComponent
        for left in [
            [main], [main, main + "-wal"], [main + "-shm"], [main + "-wal", main + "-shm"],
        ] {
            let folder = newFolder()
            defer { remove(folder) }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for name in left { try Data().write(to: folder.appending(path: name)) }
            let next = subject("Next")
            do {
                let store = try await NightcueStores(folder: folder).subjects
                #expect(try await store.all().isEmpty, "\(left)")
                try await store.save(next)
            }
            #expect(try await NightcueStores(folder: folder).subjects.all() == [next], "\(left)")
        }
    }

    /// A file that SQLite never touches: only finishing the deletion removes it, not the new store.
    @Test func theNextOpeningRemovesEveryFileOfTheRest() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let name = unusualName()
        let support = folder.appending(path: ".nightcue_SUPPORT")
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        try Data(name.utf8).write(to: support.appending(path: "large"))
        #expect(try await NightcueStores(folder: folder).subjects.all().isEmpty)
        #expect(try files(holding: name, under: folder).isEmpty)
    }

    /// The main file isn't seen then. That must never look like a deletion that was cut short.
    @Test func aFolderThatCannotBeReadLosesNothing() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let saved = subject("One")
        do { try await NightcueStores(folder: folder).subjects.save(saved) }
        try await untilClosed(try database(under: folder))
        func allow(_ mode: Int) throws {
            try FileManager.default.setAttributes(
                [.posixPermissions: mode], ofItemAtPath: folder.path)
        }
        // Files may be made and removed, but not listed.
        try allow(0o333)
        defer { try? allow(0o755) }
        await #expect(throws: (any Error).self) { try await NightcueStores(folder: folder) }
        await #expect(throws: (any Error).self) { try await NightcueStores.erase(folder: folder) }
        try allow(0o755)
        #expect(try await NightcueStores(folder: folder).subjects.all() == [saved])
    }

    /// A folder with other files only holds no store, and nothing that was cut short.
    @Test func filesThatAreNotOursStay() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let other = folder.appending(path: "other.txt")
        try Data("other".utf8).write(to: other)
        _ = try await NightcueStores(folder: folder).subjects.all()
        try await untilClosed(try database(under: folder))
        try await NightcueStores.erase(folder: folder)
        #expect(try files(under: folder).map(\.lastPathComponent) == ["other.txt"])
    }
}

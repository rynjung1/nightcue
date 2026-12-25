import Foundation
import NightcueCore
import NightcueSessions
import Testing

private func subject(_ name: String) -> Subject {
    Subject(
        id: UUID(), name: name, signatureID: SignatureID(rawValue: "sig-01"),
        studyApps: [.googleDocs], schedule: [])
}

/// Saves a subject, closes the store, and breaks the start of its file. The name stays readable.
private func makeDamagedStore(in folder: URL, holding name: String) async throws {
    do {
        let store = try await NightcueStores(folder: folder).subjects
        try await store.save(subject(name))
    }
    // Opened once more, so that the name is in the main file and not only in the side file.
    _ = try await NightcueStores(folder: folder).subjects.all()
    let file = try database(under: folder)
    try await untilClosed(file)
    let handle = try FileHandle(forWritingTo: file)
    try handle.write(contentsOf: Data(repeating: 0x5A, count: 100))
    try handle.close()
}

@Suite(.serialized) struct DamagedStoreAcceptanceTests {
    @Test func erasingADamagedStoreLeavesNoNameAndANewStoreOpens() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let name = unusualName()
        try await makeDamagedStore(in: folder, holding: name)
        await #expect(throws: (any Error).self) { try await NightcueStores(folder: folder) }
        #expect(try !files(holding: name, under: folder).isEmpty)

        try await NightcueStores.erase(folder: folder)
        if FileManager.default.fileExists(atPath: folder.path) {
            let holding = try files(holding: name, under: folder)
            #expect(holding.isEmpty, "Still in \(holding)")
        }

        let store = try await NightcueStores(folder: folder).subjects
        #expect(try await store.all().isEmpty)
        let next = subject("Next")
        try await store.save(next)
        #expect(try await NightcueStores(folder: folder).subjects.all() == [next])
    }

    /// As iOS leaves a store that it ended in the middle of its work, with the main file damaged. The
    /// user didn't ask to delete anything, so everything stays, also the side file with what was saved.
    @Test func aDamagedMainFileBesideASideFileIsLeftAlone() async throws {
        let (used, folder) = (newFolder(), newFolder())
        defer {
            remove(used)
            remove(folder)
        }
        let stores = try await NightcueStores(folder: used)
        let name = unusualName()
        try await stores.subjects.save(subject(name))
        // Copied while it is open, as closing it may empty the side file.
        try FileManager.default.copyItem(at: used, to: folder)
        let main = try database(under: folder)
        let side = URL(filePath: main.path + "-wal")
        let damaged = Data(repeating: 0x5A, count: 40_000)
        try damaged.write(to: main)
        let saved = try Data(contentsOf: side)
        try #require(!saved.isEmpty)
        #expect(try files(holding: name, under: folder) == [side.lastPathComponent])
        let before = Set(try files(under: folder).map(\.lastPathComponent))

        await #expect(throws: (any Error).self) { try await NightcueStores(folder: folder) }
        #expect(try Data(contentsOf: main) == damaged)
        #expect(try Data(contentsOf: side) == saved)
        #expect(before.isSubset(of: try files(under: folder).map(\.lastPathComponent)))
        #expect(try await stores.subjects.all().map(\.name) == [name])
    }

    @Test func erasingAnOpenStoreIsRefusedAndChangesNothing() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let stores = try await NightcueStores(folder: folder)
        let saved = subject("One")
        try await stores.subjects.save(saved)
        await #expect(throws: (any Error).self) {
            try await NightcueStores.erase(folder: folder)
        }
        #expect(try await stores.subjects.all() == [saved])
        #expect(try await NightcueStores(folder: folder).subjects.all() == [saved])
    }

    /// Closing one of two openings must not make the store look closed.
    @Test func erasingIsRefusedWhileOneOfTwoOpeningsIsLeft() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let kept = try await NightcueStores(folder: folder)
        let saved = subject("One")
        do {
            let other = try await NightcueStores(folder: folder)
            try await other.subjects.save(saved)
        }
        // A third opening, which comes and goes after the second is gone.
        _ = try await NightcueStores(folder: folder).subjects.all()
        await #expect(throws: (any Error).self) {
            try await NightcueStores.erase(folder: folder)
        }
        #expect(try await kept.subjects.all() == [saved])
    }

    @Test func erasingWhereThereIsNoStoreDoesNothing() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        try await NightcueStores.erase(folder: folder)
        #expect(try await NightcueStores(folder: folder).subjects.all().isEmpty)
    }

    @Test(.timeLimit(.minutes(5))) func aCleanUpThatIsStillDueCanBeSeen() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let reader: OpenReader
        do {
            let stores = try await NightcueStores(folder: folder)
            #expect(await stores.isCleanUpDue() == false)
            #expect(stores.wasCleanUpDueAtOpening == false)
            try await stores.subjects.save(subject("One"))
            reader = try OpenReader(try database(under: folder))
            await #expect(throws: (any Error).self) { try await stores.subjects.deleteAll() }
            #expect(await stores.isCleanUpDue())
        }
        do {
            let stores = try await NightcueStores(folder: folder)
            #expect(stores.wasCleanUpDueAtOpening)
            #expect(await stores.isCleanUpDue(), "The reader is still in the way")
        }
        reader.close()
        let stores = try await NightcueStores(folder: folder)
        #expect(stores.wasCleanUpDueAtOpening)
        #expect(await stores.isCleanUpDue() == false)
    }
}

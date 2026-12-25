import Foundation
import Testing

@testable import ButtonsKit

@Suite struct NoteLogTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let ran = Note.Event.ran(
        .stopB, Surroundings(process: .widgetExtension, appInit: .none, lock: .cannotTell))

    @Test func notesAreThereAfterARestartAndCanBeCleared() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = NoteLog(folder: folder)
        await log.add(ran)
        await log.add(.did(.stopB, .noSoundHere))
        #expect(await log.unsaved == 0)
        let again = NoteLog(folder: folder)
        #expect(await again.all().map(\.event) == [ran, .did(.stopB, .noSoundHere)])
        try await again.clear()
        #expect(await NoteLog(folder: folder).all().isEmpty)
        await again.add(.ended(.limit))
        #expect(await again.all().count == 1)
    }

    /// The process was ended in the middle of a line.
    @Test func aLineCutShortSpoilsOnlyItself() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = NoteLog(folder: folder)
        await log.add(ran)
        let handle = try FileHandle(forWritingTo: folder.appending(path: "notes.jsonl"))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("\n{\"time\":1".utf8))
        try handle.close()
        await log.add(.ended(.limit))
        #expect(await log.all().map(\.event) == [ran, .ended(.limit)])
    }

    @Test func aNoteThatCanNotBeWrittenIsShownAndWrittenLater() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        // A file where the folder should be.
        try Data().write(to: folder)
        let log = NoteLog(folder: folder)
        await log.add(ran)
        #expect(await log.unsaved == 1)
        #expect(await log.all().count == 1)
        try FileManager.default.removeItem(at: folder)
        await log.add(.ended(.limit))
        #expect(await log.unsaved == 0)
        #expect(await log.all().map(\.event) == [ran, .ended(.limit)])
    }

    @Test func aNoteSaysWhatIsNotKnown() {
        #expect(
            Note(time: .now, event: ran).text
                == "Stop B ran in the extension, no app init here, can't tell if locked")
    }
}

/// These tests run in no app of ours, so an action can neither make a sound nor claim an app's init.
@Test func outsideTheAppNothingIsGuessed() async {
    #expect(await Surroundings.now().lock == .cannotTell)
}

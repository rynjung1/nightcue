import Foundation
import Testing

@testable import ButtonsKit

private func ran(
    _ action: Action, id: UUID = UUID(), _ process: ProcessKind = .app, isFirst: Bool = false,
    lock: Lock = .open, seconds: Double? = 60
) -> Note.Event {
    .ran(
        action, id: id,
        Surroundings(
            process: process, appInit: process == .app ? .finished : .none, lock: lock,
            isFirst: isFirst, secondsSinceInit: process == .app ? seconds : nil))
}

@Suite struct NoteLogTests {
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let note = ran(.stopB, .widgetExtension)

    @Test func notesAreThereAfterARestartAndCanBeCleared() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let events: [Note.Event] = [
            note, .did(id: UUID(), .noSoundHere), .checklist(.answered(step: "a", "It didn't")),
        ]
        let log = NoteLog(folder: folder)
        for event in events { await log.add(event) }
        #expect(await log.unsaved == 0)
        let again = NoteLog(folder: folder)
        #expect(await again.all().map(\.event) == events)
        try await again.clear()
        #expect(await NoteLog(folder: folder).all().isEmpty)
        await again.add(.ended(.limit))
        #expect(await again.all().count == 1)
    }

    /// The process was ended in the middle of a line.
    @Test func aLineCutShortSpoilsOnlyItself() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = NoteLog(folder: folder)
        await log.add(note)
        let handle = try FileHandle(forWritingTo: folder.appending(path: "notes.jsonl"))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("\n{\"time\":1".utf8))
        try handle.close()
        await log.add(.ended(.limit))
        #expect(await log.all().map(\.event) == [note, .ended(.limit)])
    }

    @Test func aNoteThatCanNotBeWrittenIsShownAndWrittenLater() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        // A file where the folder should be.
        try Data().write(to: folder)
        let log = NoteLog(folder: folder)
        await log.add(note)
        #expect(await log.unsaved == 1)
        #expect(await log.all().count == 1)
        try FileManager.default.removeItem(at: folder)
        await log.add(.ended(.limit))
        #expect(await log.unsaved == 0)
        #expect(await log.all().map(\.event) == [note, .ended(.limit)])
    }
}

@Suite struct ChecklistTests {
    private func notes(_ events: [Note.Event]) -> [Note] {
        events.enumerated().map {
            Note(time: Date(timeIntervalSince1970: Double($0.offset)), event: $0.element)
        }
    }
    /// All steps before this one are done.
    private func upTo(_ id: String) -> [Note.Event] {
        Step.all.prefix { $0.id != id }.map { .checklist(.next(step: $0.id)) }
    }

    @Test func anActionIsOneLine() {
        let (first, second) = (UUID(), UUID())
        let lines = Line.all(
            from: notes([
                ran(.start, id: first, isFirst: true, seconds: 0.2),
                ran(.stopB, id: second, .widgetExtension, lock: .cannotTell),
                .did(id: first, .stoppedWhileStarting),
            ]))
        #expect(lines.count == 2)
        #expect(
            lines.first?.text == "Start in the app, FIRST in this process, app init done "
                + "\(0.2.formatted(.number.precision(.fractionLength(1)))) s before, "
                + "phone open or just locked, stopped while starting")
        #expect(
            lines.last?.text
                == "Stop B in the extension, can't tell if locked, ended before it was done")
    }

    @Test func thereAreFourteenTrialsBetweenTheOthers() {
        #expect(Step.all.count == 17 && Set(Step.all.map(\.id)).count == 17)
        #expect(Step.all.filter { $0.action != nil }.count == 14)
        #expect(Checklist(notes: []).step?.id == "ready")
        #expect(
            Checklist(notes: notes(Step.all.map { .checklist(.next(step: $0.id)) })).step == nil)
    }

    @Test func withoutTheActionsInShortcutsThereIsNoNextStep() {
        let list = Checklist(
            notes: notes(upTo("listed") + [.checklist(.answered(step: "listed", "No"))]))
        #expect(!list.isComplete && list.problem != nil)
        let good = Checklist(
            notes: notes(
                upTo("listed") + [.checklist(.answered(step: "listed", "Yes, all three"))]))
        #expect(good.isComplete && good.problem == nil)
    }

    @Test func anActionOfTheStepBeforeDoesNotCount() {
        let step = "background-control-Stop A"
        let old: [Note.Event] = [ran(.stopA)] + upTo(step)
        let answer = Note.Event.checklist(.answered(step: step, "Beat stopped"))
        // Another action and a button of the checklist don't either.
        let without = Checklist(notes: notes(old + [ran(.start), .byHand(.started), answer]))
        #expect(without.step?.id == step && without.needsWidget && !without.isComplete)
        #expect(without.noted.count == 1)
        let says = Note.Event.checklist(.widgetSays(step: step, "Widget says extension"))
        #expect(Checklist(notes: notes(old + [answer, says])).isComplete)
        let with = Checklist(notes: notes(old + [ran(.stopA), answer]))
        #expect(!with.needsWidget && with.isComplete && with.problem == nil)
    }

    @Test func anAppThatWasNotClosedIsNoticed() {
        let step = "closed-widget-Start"
        func problem(isFirst: Bool, seconds: Double) -> String? {
            Checklist(notes: notes(upTo(step) + [ran(.start, isFirst: isFirst, seconds: seconds)]))
                .problem
        }
        #expect(problem(isFirst: true, seconds: 0.3) == nil)
        #expect(problem(isFirst: false, seconds: 0.3) != nil)
        // The first action, but the app had been opened by hand.
        #expect(problem(isFirst: true, seconds: 40) != nil)
    }

    @Test func aPhoneThatWasNotLockedIsNoticed() {
        let step = "locked-Start"
        func list(_ lock: Lock, _ more: [Note.Event] = []) -> Checklist {
            Checklist(
                notes: notes(
                    upTo(step) + [
                        ran(.start, lock: lock), .checklist(.answered(step: step, "Beat started")),
                    ] + more))
        }
        #expect(list(.open).problem != nil)
        #expect(list(.locked).problem == nil && !list(.locked).isComplete)
        #expect(list(.locked, [.checklist(.askedToUnlock(step: step, "No"))]).isComplete)
    }

    @Test func aStepDoneAgainForgetsItsAnswersAndNotes() {
        let step = "closed-widget-Start"
        let list = Checklist(
            notes: notes(
                upTo(step) + [
                    ran(.start), .checklist(.answered(step: step, "It didn't")),
                    .checklist(.again(step: step)),
                ]))
        #expect(list.step?.id == step && list.answer == nil && list.noted.isEmpty)
    }
}

/// These tests run in no app of ours, so an action can neither claim an app's init nor a lock.
@Test func outsideTheAppNothingIsGuessed() async {
    let (first, second) = (await Surroundings.now(), await Surroundings.now())
    #expect(first.lock == .cannotTell && first.secondsSinceInit == nil)
    #expect(first.isFirst && !second.isFirst)
}

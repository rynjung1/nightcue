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
        #expect(without.step?.id == step && without.widgetQuestion != nil && !without.isComplete)
        #expect(without.noted.count == 1)
        let says = Note.Event.checklist(.widgetSays(step: step, "Widget says extension"))
        #expect(Checklist(notes: notes(old + [answer, says])).isComplete)
        let id = UUID()
        let with = Checklist(
            notes: notes(
                old + [.byHand(.started), ran(.stopA, id: id), .did(id: id, .stopped), answer]))
        #expect(with.widgetQuestion == nil && with.isComplete && with.problem == nil)
    }

    @Test func anAppThatWasNotClosedIsNoticed() {
        let step = "closed-widget-Start"
        func problem(isFirst: Bool, seconds: Double) -> String? {
            Checklist(
                notes: notes(
                    upTo(step) + [
                        ran(.start, isFirst: isFirst, seconds: seconds),
                        // A second tap doesn't change what the first one showed.
                        ran(.start, seconds: seconds + 3),
                        .checklist(.answered(step: step, "Beat started")),
                    ])
            ).problem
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
        #expect(list(.open).problem != nil && list(.cannotTell).problem != nil)
        #expect(list(.open).problem != list(.cannotTell).problem)
        #expect(list(.locked).problem == nil && !list(.locked).isComplete)
        #expect(list(.locked, [.checklist(.askedToUnlock(step: step, "No"))]).isComplete)
    }

    @Test(arguments: ["background-widget-Start", "automation-Stop A"])
    func anAppThatWasClosedInTheBackgroundIsNoticed(step: String) throws {
        let action = try #require(Step.all.first { $0.id == step }?.action)
        func problem(isFirst: Bool) -> String? {
            let id = UUID()
            return Checklist(
                notes: notes(
                    upTo(step) + [
                        ran(action, id: id, isFirst: isFirst, seconds: 0.4), .did(id: id, .stopped),
                        .checklist(.answered(step: step, "Can't tell")),
                    ])
            ).problem
        }
        #expect(problem(isFirst: true)?.contains("was closed") == true)
        #expect(problem(isFirst: false) == nil)
    }

    /// The widget still shows the line of an earlier step, or of the first try.
    @Test func anOlderLineOfTheWidgetIsRuledOutByItsTime() throws {
        let step = "background-control-Stop B"
        let first = upTo(step) + [.checklist(.answered(step: step, "It didn't"))]
        let again = first + [.checklist(.again(step: step))]
        func time(_ index: Int) -> String {
            Date(timeIntervalSince1970: Double(index)).formatted(
                .dateTime.hour().minute().second())
        }
        let old = try #require(Checklist(notes: notes(first)).widgetQuestion)
        #expect(old.contains("Stop B") && old.contains("after \(time(first.count - 2))"))
        let new = try #require(Checklist(notes: notes(again)).widgetQuestion)
        #expect(new.contains("after \(time(again.count - 1))"))
    }

    @Test func aStopWithoutABeatProvesNothing() {
        func problem(_ step: String, _ events: [Note.Event]) -> String? {
            Checklist(
                notes: notes(
                    upTo(step) + events + [.checklist(.answered(step: step, "Beat stopped"))])
            ).problem
        }
        let (stopA, stopB, id) = ("background-widget-Stop A", "background-control-Stop B", UUID())
        let late: [Note.Event] = [
            .byHand(.started), .ended(.limit), ran(.stopA, id: id), .did(id: id, .nothingPlayed),
        ]
        #expect(problem(stopA, late) != nil)
        #expect(
            problem(stopA, [.byHand(.started), ran(.stopA, id: id), .did(id: id, .stopped)]) == nil)
        // One that the app didn't see: its beat has to last until the answer, which then stops it.
        #expect(problem(stopB, []) != nil)
        #expect(problem(stopB, [.byHand(.noHeadphones)]) != nil)
        #expect(problem(stopB, [.byHand(.started), .ended(.limit)]) != nil)
        #expect(problem(stopB, [.byHand(.started), .ended(.headphonesGone)]) != nil)
        #expect(
            problem(
                stopB, [.byHand(.started), .ended(.limit), .byHand(.started), .byHand(.stopped)])
                == nil)
        // With the app closed no beat can be on, and the step says so.
        #expect(
            problem(
                "closed-widget-Stop A",
                [ran(.stopA, id: id, isFirst: true, seconds: 0.4), .did(id: id, .nothingPlayed)])
                == nil)
    }

    @Test func theStepShowsWhatItsButtonDid() {
        #expect(Checklist(notes: notes([ran(.start)])).lastButton == nil)
        let list = Checklist(notes: notes([.byHand(.started), .byHand(.noHeadphones)]))
        #expect(list.lastButton?.text.contains("no headphones") == true)
    }

    @Test func aStepDoneAgainForgetsItsAnswersAndNotes() {
        let step = "closed-widget-Start"
        let list = Checklist(
            notes: notes(
                upTo(step) + [
                    ran(.start), .checklist(.answered(step: step, "It didn't")),
                    .checklist(.again(step: step)),
                ]))
        #expect(list.step?.id == step && list.tries == 1)
        #expect(list.answer == nil && list.noted.isEmpty)
    }
}

/// These tests run in no app of ours, so an action can neither claim an app's init nor a lock.
@Test func outsideTheAppNothingIsGuessed() async {
    let (first, second) = (await Surroundings.now(), await Surroundings.now())
    #expect(first.lock == .cannotTell && first.secondsSinceInit == nil)
    #expect(first.isFirst && !second.isFirst)
}

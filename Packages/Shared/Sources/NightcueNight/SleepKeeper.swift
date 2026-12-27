import Foundation

/// Knows the last sleep, and writes it to the memory, one write at a time. It belongs to one actor and is only
/// used there. Only ``finish(isolation:)``, ``read(isolation:)`` and ``remember(_:isolation:)`` make their caller wait for
/// the memory.
///
/// An end in a new start of the app has to read first which sleep it ends. Reading may hang, so it holds up no write,
/// and a night that begins gives it up.
final class SleepKeeper {
    private enum Change {
        case start(SleepStart)
        case end
    }

    /// A reading for an end, and who waits for it.
    private final class Reading {
        var waiting: [CheckedContinuation<Void, Never>] = []

        func stopWaiting() {
            for waiter in waiting { waiter.resume() }
            waiting = []
        }
    }

    /// Makes what has to be remembered from what is known, and whether the memory is there but can't be read.
    typealias Edit = @Sendable (_ known: SleepStart?, _ isUnreadable: Bool) -> SleepStart

    /// Something to remember. The answer says whether it was written.
    private struct Note {
        let edit: Edit
        let isWritten = Answer<Bool>()
    }

    /// How long ``finish(isolation:)`` waits for a reading. A small file takes far less.
    private static let longestReading = Duration.seconds(1)

    /// How long a note may take.
    private static let longestNote = Duration.seconds(10)

    private let memory: SleepMemory
    private let timer: NightTimer
    /// The last sleep that a night was started for, as far as it is known here. Its open night is only cleared
    /// once that is written, so that another end tries again.
    private(set) var sleep: SleepStart?
    private var didReadingFail = false
    /// The memory is there but can't be read, so it isn't known what it holds.
    var isUnreadable: Bool { sleep == nil && didReadingFail }
    /// What has to be written next. A newer change takes the place of an older one: a start says everything, and an
    /// end writes the whole ``sleep`` too.
    private var next: Change?
    /// Written after ``next``, so that it is part of what that has written.
    private var note: Note?
    private var task: Task<Void, Never>?
    private var reading: Reading?
    private var isClosed = false

    init(memory: SleepMemory, timer: NightTimer) {
        self.memory = memory
        self.timer = timer
    }

    /// Reads the last sleep, unless it is known already. If it can't be read, it stays unknown.
    func read(isolation: isolated any Actor) async {
        guard sleep == nil else { return }
        do {
            let read = try await memory.load()
            didReadingFail = false
            // A night may have begun meanwhile.
            if sleep == nil { sleep = read }
        } catch {
            didReadingFail = true
        }
    }

    /// Remembers that a night of this sleep has begun and is open.
    func begin(_ sleep: SleepStart, isolation: isolated any Actor) {
        giveUpReading()
        self.sleep = sleep
        change(.start(sleep), isolation: isolation)
    }

    /// Remembers that no night is open, also none of an earlier start of the app. Writes nothing if none
    /// was.
    func end(isolation: isolated any Actor) {
        guard sleep == nil else { return change(.end, isolation: isolation) }
        guard !isClosed, reading == nil else { return }
        let reading = Reading()
        self.reading = reading
        Task { await self.readForEnd(reading, isolation: isolation) }
    }

    /// Changes what is remembered, and returns whether that is written. After 10 seconds it gives up. A write
    /// that is on its way then may still land. One call at a time.
    func remember(_ edit: @escaping Edit, isolation: isolated any Actor) async -> Bool {
        let note = Note(edit: edit)
        let limit = Task { await self.giveUp(note, isolation: isolation) }
        // Its own task, as the reading may hang.
        Task { await self.write(note, isolation: isolation) }
        defer { limit.cancel() }
        // It is never an error.
        return (try? await note.isWritten.wait(isolation: isolation)) ?? false
    }

    private func giveUp(_ note: Note, isolation: isolated any Actor) async {
        try? await timer.sleep(for: Self.longestNote)
        note.isWritten.give(.success(false))
    }

    private func write(_ note: Note, isolation: isolated any Actor) async {
        await read(isolation: isolation)
        guard !isClosed, !note.isWritten.isGiven else {
            return note.isWritten.give(.success(false))
        }
        self.note = note
        writeIfNeeded(isolation: isolation)
    }

    /// Writes nothing from now on. A write that is on its way can't be stopped: ``finish(isolation:)`` waits
    /// for it.
    func close() {
        isClosed = true
        next = nil
        note?.isWritten.give(.success(false))
        note = nil
        giveUpReading()
    }

    /// Waits until everything so far is written, or couldn't be. Waits a second at most for a reading.
    func finish(isolation: isolated any Actor) async {
        if let reading {
            let limit = Task {
                try? await Task.sleep(for: Self.longestReading)
                stopWaiting(for: reading, isolation: isolation)
            }
            await withCheckedContinuation { reading.waiting.append($0) }
            limit.cancel()
        }
        await task?.value
    }

    private func stopWaiting(for reading: Reading, isolation: isolated any Actor) {
        reading.stopWaiting()
    }

    private func readForEnd(_ reading: Reading, isolation: isolated any Actor) async {
        await read(isolation: isolation)
        // Given up: the end came before a night that has begun, or everything is closed.
        guard self.reading === reading else { return }
        if sleep != nil { change(.end, isolation: isolation) }
        giveUpReading()
    }

    /// Nobody waits for it any more, and its answer writes nothing.
    private func giveUpReading() {
        reading?.stopWaiting()
        reading = nil
    }

    private func change(_ change: Change, isolation: isolated any Actor) {
        guard !isClosed else { return }
        next = change
        writeIfNeeded(isolation: isolation)
    }

    private func writeIfNeeded(isolation: isolated any Actor) {
        guard task == nil else { return }
        // Its own task, so that nobody who asks can cancel a write.
        task = Task { await self.writeAll(isolation: isolation) }
    }

    private func writeAll(isolation: isolated any Actor) async {
        while next != nil || note != nil {
            if let change = next {
                next = nil
                switch change {
                case .start(let sleep): try? await memory.save(sleep)
                case .end: await writeEnd(isolation: isolation)
                }
            } else if let note {
                self.note = nil
                await write(noted: note, isolation: isolation)
            }
        }
        task = nil
    }

    private func write(noted note: Note, isolation: isolated any Actor) async {
        // Until it was given up, also while it waited.
        while !note.isWritten.isGiven {
            let before = sleep
            let noted = note.edit(before, isUnreadable)
            guard (try? await memory.save(noted)) != nil else {
                return note.isWritten.give(.success(false))
            }
            if sleep == before {
                sleep = noted
                return note.isWritten.give(.success(true))
            }
            // A slow reading has answered meanwhile. Without the note in what is known now, the next write would
            // take it out of the file again.
        }
    }

    private func writeEnd(isolation: isolated any Actor) async {
        guard let open = sleep, open.openNight != nil else { return }
        var ended = open
        ended.openNight = nil
        guard (try? await memory.save(ended)) != nil else { return }
        if sleep == open { sleep = ended }
    }
}

import Foundation

/// Knows the last sleep, and writes it to the memory, one write at a time. It belongs to one actor and is only
/// used there. Only ``finish(isolation:)`` and ``read(isolation:)`` make their caller wait for the memory.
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

    /// How long ``finish(isolation:)`` waits for a reading. A small file takes far less.
    private static let longestReading = Duration.seconds(1)

    private let memory: SleepMemory
    /// The last sleep that a night was started for, as far as it is known here. Its open night is only cleared
    /// once that is written, so that another end tries again.
    private(set) var sleep: SleepStart?
    /// What has to be written next. A newer change takes the place of an older one: a start says everything, and an
    /// end writes the whole ``sleep`` too.
    private var next: Change?
    private var task: Task<Void, Never>?
    private var reading: Reading?
    private var isClosed = false

    init(memory: SleepMemory) { self.memory = memory }

    /// Reads the last sleep, unless it is known already. If it can't be read, it stays unknown.
    func read(isolation: isolated any Actor) async {
        guard sleep == nil else { return }
        let read = try? await memory.load()
        // A night may have begun meanwhile.
        if sleep == nil { sleep = read }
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

    /// Writes nothing from now on. A write that is on its way can't be stopped: ``finish(isolation:)`` waits
    /// for it.
    func close() {
        isClosed = true
        next = nil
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
        guard task == nil else { return }
        // Its own task, so that nobody who asks can cancel a write.
        task = Task { await self.writeAll(isolation: isolation) }
    }

    private func writeAll(isolation: isolated any Actor) async {
        while let change = next {
            next = nil
            switch change {
            case .start(let sleep): try? await memory.save(sleep)
            case .end: await writeEnd(isolation: isolation)
            }
        }
        task = nil
    }

    private func writeEnd(isolation: isolated any Actor) async {
        guard let open = sleep, open.openNight != nil else { return }
        var ended = open
        ended.openNight = nil
        guard (try? await memory.save(ended)) != nil else { return }
        if sleep == open { sleep = ended }
    }
}

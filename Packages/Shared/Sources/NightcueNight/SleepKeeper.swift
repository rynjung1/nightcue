import Foundation

/// Knows the last sleep, and writes it to the memory, one write at a time. It belongs to one actor and is only
/// used there. Only ``finish(isolation:)`` and ``read(isolation:)`` make their caller wait for the memory.
final class SleepKeeper {
    private enum Change {
        case start(SleepStart)
        case end
    }

    private let memory: SleepMemory
    /// The last sleep that a night was started for, as far as it is known here. Its open night is only cleared
    /// once that is written, so that another end tries again.
    private(set) var sleep: SleepStart?
    /// What has to be written next. A newer change takes the place of an older one: a start says everything, and an
    /// end writes the whole ``sleep`` too.
    private var next: Change?
    private var task: Task<Void, Never>?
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
        self.sleep = sleep
        change(.start(sleep), isolation: isolation)
    }

    /// Remembers that no night is open, also none of an earlier start of the app. Writes nothing if none
    /// was.
    func end(isolation: isolated any Actor) {
        change(.end, isolation: isolation)
    }

    /// Writes nothing from now on. A write that is on its way can't be stopped: ``finish(isolation:)`` waits
    /// for it.
    func close() {
        isClosed = true
        next = nil
    }

    /// Waits until everything so far is written, or couldn't be.
    func finish(isolation: isolated any Actor) async {
        await task?.value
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
        await read(isolation: isolation)
        // While it was read, everything may have been closed, or a night have begun.
        guard !isClosed, next == nil, let open = sleep, open.openNight != nil else { return }
        var ended = open
        ended.openNight = nil
        guard (try? await memory.save(ended)) != nil else { return }
        if sleep == open { sleep = ended }
    }
}

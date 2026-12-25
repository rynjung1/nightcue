import Foundation
import NightcueCore

/// Saves the records of the nights, one save at a time, and keeps what couldn't be saved. After a night it tries
/// that again by itself. It belongs to one actor and is only used there. Only ``finish(isolation:)`` makes its
/// caller wait for a save.
final class RecordSaver {
    /// How long it waits, during a night and after one, before it asks the store again.
    private static let pause = Duration.seconds(60)

    private struct Version {
        let summary: NightSummary
        let number: Int
    }

    private let store: any NightLogStore
    private let now: @Sendable () -> ContinuousClock.Instant
    private let timer: NightTimer

    /// The latest version of each night's record that isn't known to be saved, by `plan.night`.
    private var unsaved: [Date: Version] = [:]
    private var versionCount = 0
    private var nightCount = 0
    private var lastTry: ContinuousClock.Instant?
    /// Goes through the unsaved records, and once more if someone asked meanwhile.
    private var task: Task<Void, Never>?
    private var isAsked = false
    private var isNight = false
    /// Tries again every minute after a night, as long as something is unsaved.
    private var retries: Task<Void, Never>?
    private var isClosed = false

    init(
        store: any NightLogStore, now: @escaping @Sendable () -> ContinuousClock.Instant,
        timer: NightTimer
    ) {
        self.store = store
        self.now = now
        self.timer = timer
    }

    var hasUnsaved: Bool { !unsaved.isEmpty }
    var unsavedNights: Set<Date> { Set(unsaved.keys) }

    /// Whether the last try is long enough ago for another one during the night.
    var isDue: Bool { lastTry.map { now() - $0 >= Self.pause } ?? true }

    /// Tells that a night begins, and returns its number for ``save(_:ofNight:isolation:)``. From here on the
    /// night asks for every try.
    func beginNight() -> Int {
        isNight = true
        endRetries()
        nightCount += 1
        return nightCount
    }

    /// Tells that the night is over. What isn't saved is tried again every minute, until it is.
    func endNight(isolation: isolated any Actor) {
        isNight = false
        retryIfNeeded(isolation: isolation)
    }

    /// Saves this version as soon as the store is free, and keeps it until then. Does nothing once a later
    /// night has begun, as that one may go on with the same record, or after ``close()``.
    func save(_ summary: NightSummary, ofNight night: Int, isolation: isolated any Actor) {
        guard !isClosed, night == nightCount else { return }
        versionCount += 1
        unsaved[summary.plan.night] = Version(summary: summary, number: versionCount)
        tryAgain(isolation: isolation)
        // A cue can come back from the engine after the end.
        retryIfNeeded(isolation: isolation)
    }

    /// Saves what couldn't be saved before, if there is anything.
    func tryAgain(isolation: isolated any Actor) {
        guard hasUnsaved else { return }
        lastTry = now()
        isAsked = true
        guard task == nil else { return }
        // Its own task, so that nobody who asks can cancel a save.
        task = Task { await self.saveAll(isolation: isolation) }
    }

    private func saveAll(isolation: isolated any Actor) async {
        while isAsked {
            isAsked = false
            for night in unsaved.keys.sorted() {
                guard let version = unsaved[night] else { continue }
                let isSaved = (try? await store.save(version.summary)) != nil
                // A newer version may have come meanwhile.
                if isSaved, unsaved[night]?.number == version.number { unsaved[night] = nil }
            }
        }
        task = nil
        if !hasUnsaved { endRetries() }
    }

    private func retryIfNeeded(isolation: isolated any Actor) {
        guard !isNight, hasUnsaved, retries == nil else { return }
        retries = Task { await self.retry(isolation: isolation) }
    }

    private func retry(isolation: isolated any Actor) async {
        while true {
            // A minute after the try, and not after its beginning.
            await task?.value
            if Task.isCancelled { return }
            do {
                try await timer.sleep(for: Self.pause)
            } catch {
                // Without a wait there would be one try after the other.
                if !Task.isCancelled { retries = nil }
                return
            }
            if Task.isCancelled { return }
            tryAgain(isolation: isolation)
        }
    }

    /// A wait that goes on would keep the stores open.
    private func endRetries() {
        retries?.cancel()
        retries = nil
    }

    /// Drops what isn't saved, and saves nothing from now on. A save that is on its way can't be stopped:
    /// ``finish(isolation:)`` waits for it.
    func close() {
        isClosed = true
        unsaved = [:]
        endRetries()
    }

    /// Waits until everything that was asked for so far has been tried.
    func finish(isolation: isolated any Actor) async {
        await task?.value
    }

    /// Returns the latest nights, oldest first and at most `count`, with what isn't saved in place of what the
    /// store has.
    func nights(last count: Int, isolation: isolated any Actor) async throws -> [NightSummary] {
        // Before and after: a save can finish while the store is read, and a cue can still come in.
        var nights = unsaved.mapValues(\.summary)
        for stored in try await store.nights(last: count) where nights[stored.plan.night] == nil {
            nights[stored.plan.night] = stored
        }
        nights.merge(unsaved.mapValues(\.summary)) { _, newer in newer }
        return nights.values.sorted { $0.plan.night < $1.plan.night }.suffix(max(count, 0))
    }
}

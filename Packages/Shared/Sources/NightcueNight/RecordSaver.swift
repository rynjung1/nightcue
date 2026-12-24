import Foundation
import NightcueCore

/// Saves the records of the nights, one save at a time, and keeps what couldn't be saved. It belongs to one
/// actor and is only used there. Only ``finish(isolation:)`` waits for a save.
final class RecordSaver {
    /// How long a night waits before it asks the store again.
    private static let pause = Duration.seconds(60)

    private struct Version {
        let summary: NightSummary
        let number: Int
    }

    private let store: any NightLogStore
    private let now: @Sendable () -> ContinuousClock.Instant

    /// The latest version of each night's record that isn't known to be saved, by `plan.night`.
    private var unsaved: [Date: Version] = [:]
    private var versionCount = 0
    private var nightCount = 0
    private var lastTry: ContinuousClock.Instant?
    /// Goes through the unsaved records, and once more if someone asked meanwhile.
    private var task: Task<Void, Never>?
    private var isAsked = false
    private var isClosed = false

    init(store: any NightLogStore, now: @escaping @Sendable () -> ContinuousClock.Instant) {
        self.store = store
        self.now = now
    }

    var hasUnsaved: Bool { !unsaved.isEmpty }

    /// Whether the last try is long enough ago for another one during the night.
    var isDue: Bool { lastTry.map { now() - $0 >= Self.pause } ?? true }

    /// Tells that a night begins, and returns its number for ``save(_:ofNight:isolation:)``.
    func beginNight() -> Int {
        nightCount += 1
        return nightCount
    }

    /// Saves this version as soon as the store is free, and keeps it until then. Does nothing once a later
    /// night has begun, as that one may go on with the same record, or after ``close()``.
    func save(_ summary: NightSummary, ofNight night: Int, isolation: isolated any Actor) {
        guard !isClosed, night == nightCount else { return }
        versionCount += 1
        unsaved[summary.plan.night] = Version(summary: summary, number: versionCount)
        tryAgain(isolation: isolation)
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
    }

    /// Drops what isn't saved, and saves nothing from now on. A save that is on its way can't be stopped:
    /// ``finish(isolation:)`` waits for it.
    func close() {
        isClosed = true
        unsaved = [:]
    }

    /// Waits until everything that was asked for so far has been tried.
    func finish(isolation: isolated any Actor) async {
        await task?.value
    }

    /// Returns the latest nights, oldest first, with what isn't saved in place of what the store has.
    func nights(last count: Int, isolation: isolated any Actor) async throws -> [NightSummary] {
        // Before and after: a save can finish while the store is read, and a cue can still come in.
        var nights = unsaved.mapValues(\.summary)
        for stored in try await store.nights(last: count) where nights[stored.plan.night] == nil {
            nights[stored.plan.night] = stored
        }
        nights.merge(unsaved.mapValues(\.summary)) { _, newer in newer }
        return nights.values.sorted { $0.plan.night < $1.plan.night }
    }
}

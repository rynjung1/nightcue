import Foundation
import NightcueCore
import NightcueNight
import NightcueSessions
import Synchronization

/// Everything Nightcue keeps on the phone, and the two that work with it: the session tracker by day and the night
/// coordinator. The app makes one for its folder, and gets all of them only from here.
///
/// The store is opened when it is first needed. An opening that fails deletes nothing, and the next call tries again:
/// that also happens to a healthy store, for example before the first unlock after a restart.
///
/// Don't keep what you get for longer than you need it. While someone holds it, nothing can be deleted.
actor AppData {
    /// How long a deletion waits for those who still hold the store.
    private static let patience: Duration = .seconds(5)

    /// What works on the open store.
    private struct Opened {
        let stores: NightcueStores
        let tracker: SessionTracker
        let coordinator: NightCoordinator
    }

    private let files: AppFiles
    private let parts: NightParts
    /// The player outlives every coordinator, and so does what it hasn't answered yet.
    private let studySoundLedger = StudySoundLedger()
    private var opened: Opened?
    /// Whether a deletion began and isn't finished. The mark on the disk says so too, unless it couldn't be written.
    private var isDeletionDue = false

    /// Whether an opening or a deletion is going on, and who waits for it.
    private var isBusy = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    /// Opens nothing, and writes nothing.
    ///
    /// - Parameters:
    ///   - folder: A folder of its own, for nothing else.
    ///   - parts: What the nights need beside the data.
    init(folder: URL, parts: NightParts) {
        files = AppFiles(folder: folder)
        self.parts = parts
    }

    /// Starts, ends and answers for every study session. Nothing else may change one.
    func tracker() async throws -> SessionTracker { try await open().tracker }

    /// Runs the nights, and holds the only study sound and hearing check that the app may use.
    func coordinator() async throws -> NightCoordinator { try await open().coordinator }

    /// The subjects.
    func subjects() async throws -> any SubjectStore { try await open().stores.subjects }

    /// The scores of the self-checks.
    func selfChecks() async throws -> any SelfCheckStore { try await open().stores.selfChecks }

    // MARK: Delete everything

    /// Ends a night that runs, stops every sound, and removes everything Nightcue has kept. Call it only when the user
    /// asks for it, and never because an opening failed. Works on a damaged store too. Whoever asks for something
    /// meanwhile waits, and then gets new, empty data.
    ///
    /// Throws if something couldn't be removed, for example because someone still holds the store. From then on nothing
    /// opens before the rest is gone, and every call tries that first. A new start of the app knows of it only from a
    /// mark on the disk, which may not fit on a full phone. If someone also held the store then, or if iOS closed the
    /// app before the store was touched, the new start opens it whole, at most without the last sleep. The user has to
    /// ask again.
    ///
    /// Goes on if its task is cancelled.
    func deleteEverything() async throws {
        try await Task { try await self.deleteInTurn() }.value
    }

    private func deleteInTurn() async throws {
        await takeTurn()
        defer { passTurn() }
        isDeletionDue = true
        // On a full phone this can fail, and deleting makes room.
        try? files.writeMark()
        await closeAll()
        do {
            try await finishDeletion(patience: Self.patience)
        } catch {
            // There may be room now.
            if !files.hasMark { try? files.writeMark() }
            throw error
        }
    }

    /// Ends what is going on, and lets go of the store. In a function of its own, so that nothing here still holds it
    /// afterwards.
    private func closeAll() async {
        guard let last = opened else { return }
        opened = nil
        // Before anything is removed: it ends the night, refuses every sound and saves nothing any more.
        await last.coordinator.close()
        // It can fail, but the sound is off all the same, and what it couldn't save goes too.
        try? await last.tracker.settle()
    }

    /// Removes the files. The mark goes last, so that a deletion that is cut short is known. Without a mark nobody
    /// would know, so the sleep goes first: it must not outlive the store, or the next night could continue it.
    private func finishDeletion(patience: Duration) async throws {
        // If this fails, it is tried again below.
        if !files.hasMark { try? files.removeSleepForGood() }
        let deadline = ContinuousClock.now + patience
        while true {
            do {
                try await NightcueStores.erase(folder: files.store)
                break
            } catch let error as NightcueStoresError
                where error.step == .stillOpen && ContinuousClock.now < deadline
            {
                // Someone still holds it, such as a cue on its way. It has waited for a moment already.
                continue
            }
        }
        try files.removeSleep()
        try files.removeMark()
        isDeletionDue = false
    }

    // MARK: Opening

    private func open() async throws -> Opened {
        await takeTurn()
        defer { passTurn() }
        if let opened { return opened }
        if isDeletionDue || files.hasMark {
            isDeletionDue = true
            // A caller who only wants to read isn't held up for long.
            try await finishDeletion(patience: .zero)
        }
        let new = join(try await NightcueStores(folder: files.store))
        opened = new
        return new
    }

    /// Makes the tracker and the coordinator for a store. The tracker holds the coordinator's study sound, and the
    /// coordinator only knows the tracker, so that neither outlives the other's use.
    private func join(_ stores: NightcueStores) -> Opened {
        let link = TrackerLink()
        let parts = parts
        let coordinator = NightCoordinator(
            engine: parts.engine, hearingCheck: parts.hearingCheck, studySound: parts.studySound,
            microphoneIsAllowed: { parts.microphoneIsAllowed() },
            studyData: StudyData(
                settle: { try await link.tracker().settle() },
                usableSessions: { try await link.tracker().overview(from: $0, to: $1).usable },
                subjects: stores.subjects, nights: stores.nights),
            planner: parts.planner, maxCueTime: parts.maxCueTime, clock: parts.clock,
            sleepMemory: SleepMemory(file: files.sleep), sleepSignal: parts.sleepSignal,
            makeController: parts.makeController, now: parts.uptime, extraTime: parts.extraTime,
            studySoundLedger: studySoundLedger)
        let tracker = SessionTracker(
            subjects: stores.subjects, sessions: stores.sessions, player: coordinator.studySound,
            clock: parts.clock, uptime: parts.uptime)
        link.set(tracker)
        return Opened(stores: stores, tracker: tracker, coordinator: coordinator)
    }

    // MARK: One at a time

    private func takeTurn() async {
        guard isBusy else {
            isBusy = true
            return
        }
        await withCheckedContinuation { waiting.append($0) }
    }

    private func passTurn() {
        if waiting.isEmpty {
            isBusy = false
        } else {
            waiting.removeFirst().resume()
        }
    }
}

/// The coordinator is made before the tracker, which needs its study sound. This tells the one about the other.
private final class TrackerLink: Sendable {
    /// Nobody holds the tracker any more, so its sessions can't be read. Never an empty list: a night would be planned
    /// as if nothing had been studied.
    struct Gone: Error {}

    private struct State {
        weak var tracker: SessionTracker?
    }
    private let state = Mutex(State())

    func set(_ tracker: SessionTracker) { state.withLock { $0.tracker = tracker } }

    func tracker() throws -> SessionTracker {
        guard let tracker = state.withLock({ $0.tracker }) else { throw Gone() }
        return tracker
    }
}

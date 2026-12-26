import Foundation
import NightcueCore

/// Everything Nightcue keeps on the phone. Open it once, in the app: a widget must not open it, as
/// another process that reads holds up the clean-up after a delete.
public struct NightcueStores: Sendable {
    /// The subjects.
    public let subjects: any SubjectStore
    /// The study sessions.
    public let sessions: any StudySessionStore
    /// The records of the nights.
    public let nights: any NightLogStore
    /// The scores of the self-checks.
    public let selfChecks: any SelfCheckStore

    private let file: StoreFile

    /// Opens the store in `folder`, and makes the folder if it isn't there.
    ///
    /// Every file of the store lies in the folder, which is marked as left out of backups each time.
    /// If an earlier `deleteAll()` couldn't finish its clean-up, it is finished here, for about a
    /// second at most. If that fails too, the store opens all the same and the next opening tries
    /// again.
    ///
    /// An ``erase(folder:)`` that was cut short is finished before the store is opened.
    ///
    /// Each opening also writes to the store, to forget old changes. If another process holds the
    /// store, that can take minutes.
    ///
    /// - Parameter folder: A folder of its own, for nothing else.
    /// - Throws: ``NightcueStoresError`` if the folder can't be made, if the store is damaged or
    ///   can't be read yet, or if an `erase` that was cut short can't be finished. A store that
    ///   Ryan didn't ask to erase is never deleted or replaced.
    public init(folder: URL) async throws {
        file = try await StoreFile.open(folder)
        subjects = StoredSubjects(file: file)
        sessions = StoredSessions(file: file)
        nights = StoredNights(file: file)
        selfChecks = StoredScores(file: file)
    }

    /// Whether a clean-up after a deletion was due when this opening began, also if it is done
    /// by now. The deletion may even have been cut short before it deleted anything: then what it
    /// was meant to delete is still there.
    ///
    /// It covers one `deleteAll()`, not several in a row: if the app is killed between two of them,
    /// this stays false. To delete everything, use ``erase(folder:)``, which covers all kinds, or
    /// keep a mark of your own until the last one is done.
    public var wasCleanUpDueAtOpening: Bool { file.wasCleanUpDue }

    /// Whether a clean-up after a deletion is due now: deleted text may still be in a file.
    public func isCleanUpDue() async -> Bool { await file.isCleanUpDue }

    /// The nights and study sessions whose content can't be read, oldest first, those without a date
    /// last. It only reads. Each of them makes reading fail for every range that it is in, and
    /// one without a date for all ranges, unless its date is only a stand-in.
    ///
    /// - Throws: ``NightcueStoresError`` if the store can't be read. Then nobody knows what is damaged.
    public func damagedEntries() async throws -> [DamagedEntry] {
        try await file.read { try $0.damagedEntries() }
    }

    /// Deletes one damaged entry for good, and removes its text from the files. Call it only when Ryan
    /// has confirmed this very entry.
    ///
    /// If the entry is gone already nothing happens, and that is no error.
    ///
    /// - Throws: ``NightcueStoresError``. With the step `entryChanged` the entry isn't what it was, or
    ///   can be read by now, and it stays. With `cleanUp` it is gone, but its text may still be in a
    ///   file, and the next opening tries again. With any other step it stays.
    public func delete(_ entry: DamagedEntry) async throws { try await file.delete(entry) }

    /// Removes the store in `folder` for good, without opening it. This works on a damaged store too.
    ///
    /// Call it only when Ryan explicitly asks to delete everything. Never call it because an opening
    /// failed: that also happens to a healthy store, for example before the first unlock after a
    /// restart, or when the phone is full.
    ///
    /// A ``SessionTracker`` holds the stores, and may be playing a sound. So call its
    /// ``SessionTracker/settle()`` first, go on if that throws, let go of the tracker, and then erase.
    ///
    /// It works on a full phone too. If it is cut short, the next opening finishes it before it opens
    /// the store, and so does another call. It does nothing
    /// if there is no store in the folder, and leaves files alone that aren't the store's.
    ///
    /// Never move or rename the folder while the store is open: it is recognised by its path, so an
    /// open store would then look closed and could be erased.
    ///
    /// - Throws: ``NightcueStoresError``. With the step `stillOpen` nothing was changed: let go of
    ///   every ``NightcueStores`` of this folder, and of its stores, first. It waits half a second
    ///   for that. If its task is cancelled while it waits, it throws `CancellationError`, and
    ///   nothing was changed either.
    public static func erase(folder: URL) async throws {
        try await StoreFile.erase(StoreFolder(url: folder))
    }
}

/// Why a store call failed. It holds no values from the store, so it may be shown or logged.
public struct NightcueStoresError: Error, Equatable, Sendable {
    /// What the store was doing.
    public enum Step: String, Sendable {
        /// Making the folder.
        case makeFolder
        /// Marking the folder as left out of backups.
        case excludeFromBackup
        /// Opening the store's file.
        case open
        /// Reading.
        case read
        /// Saving or deleting. Nothing was changed.
        case write
        /// Deleting a damaged entry that was changed meanwhile, or can be read again. Nothing was
        /// deleted: ask again for the damaged ones.
        case entryChanged
        /// Noting that a clean-up is due. Nothing was deleted.
        case noteCleanUp
        /// Removing what was deleted from the files. It is gone for every reader, but its text may
        /// still be in a file. The next opening, or another deletion, tries again.
        case cleanUp
        /// Removing the whole store. It may be gone in part, or not at all.
        case erase
        /// Removing the whole store was refused, as it is open. Nothing was changed.
        case stillOpen
    }

    /// What the store was doing.
    public let step: Step
    /// The system's number for the error, for looking it up.
    public let code: Int

    init(_ step: Step, code: Int) {
        self.step = step
        self.code = code
    }

    /// Keeps only the number of `error`: its text can hold the values of the row that failed.
    init(_ step: Step, _ error: any Error) {
        self.init(step, code: (error as NSError).code)
    }
}

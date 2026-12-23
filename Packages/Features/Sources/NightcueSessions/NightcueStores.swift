import Foundation
import NightcueCore

/// Everything Nightcue keeps on the phone. Open it once, in the app: a widget must not open it, as
/// another process that reads holds up the clean-up after a delete.
public struct NightcueStores: Sendable {
    /// The subjects.
    public let subjects: any SubjectStore

    /// Opens the store in `folder`, and makes the folder if it isn't there.
    ///
    /// Every file of the store lies in the folder, which is marked as left out of backups each time.
    /// If an earlier `deleteAll()` couldn't finish its clean-up, it is finished here, for about a
    /// second at most. If that fails too, the store opens all the same and the next opening tries
    /// again.
    ///
    /// - Parameter folder: A folder of its own, for nothing else.
    /// - Throws: ``NightcueStoresError`` if the folder can't be made, or the store is damaged or
    ///   can't be read yet. Nothing is deleted or replaced then.
    public init(folder: URL) async throws {
        subjects = StoredSubjects(file: try await StoreFile.open(folder))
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
        /// Noting that a clean-up is due. Nothing was deleted.
        case noteCleanUp
        /// Removing what was deleted from the files. It is gone for every reader, but its text may
        /// still be in a file. The next opening, or another `deleteAll()`, tries again.
        case cleanUp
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
        self.init(step, code: (error as? NightcueStoresError)?.code ?? (error as NSError).code)
    }
}

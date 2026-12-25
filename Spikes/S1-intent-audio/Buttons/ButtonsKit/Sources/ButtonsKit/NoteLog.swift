import Foundation

/// What became of the sound.
public enum Outcome: String, Codable, Sendable {
    case started, playsAlready, stopped, stoppedWhileStarting, nothingPlayed, noHeadphones, failed
    /// Another process than the app's, so there is no sound to start or stop.
    case noSoundHere
}

/// Why the sound ended without an action.
public enum End: String, Codable, Sendable {
    case limit, headphonesGone, interrupted
}

public struct Note: Codable, Equatable, Sendable {
    public enum Event: Codable, Equatable, Sendable {
        /// Written before the action touches the sound, so that one that is ended halfway is seen too.
        case ran(Action, id: UUID, Surroundings)
        case did(id: UUID, Outcome)
        /// A button of the checklist, which is no action.
        case byHand(Outcome)
        case ended(End)
        case checklist(Checklist.Event)
    }
    public var time: Date
    public var event: Event
}

/// The notes of this process, in a file of its own. The app and the extension each have their own
/// folder, and neither can read the other's.
///
/// The file keeps the default protection, so it can be written while the phone is locked, and is left
/// out of backups.
public actor NoteLog {
    public static let shared = NoteLog(
        folder: .applicationSupportDirectory.appending(path: "Notes"))

    private let folder: URL
    private let file: URL
    /// Not written yet.
    private var waiting: [Note] = []

    init(folder: URL) {
        self.folder = folder
        file = folder.appending(path: "notes.jsonl")
    }

    /// Adds what Ryan tapped in the checklist.
    public func add(_ event: Checklist.Event) { add(.checklist(event)) }

    func add(_ event: Note.Event, at time: Date = Date()) {
        waiting.append(Note(time: time, event: event))
        do {
            try write(waiting)
            waiting = []
        } catch {
            // Still shown, and tried again with the next note.
        }
    }

    /// Oldest first.
    public func all() -> [Note] {
        guard let data = try? Data(contentsOf: file) else { return waiting }
        let decoder = JSONDecoder()
        return data.split(separator: 0x0A).compactMap {
            try? decoder.decode(Note.self, from: Data($0))
        } + waiting
    }

    /// Notes that would be lost if the process ended now.
    public var unsaved: Int { waiting.count }

    /// Throws if the notes are still there.
    public func clear() throws {
        if FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file)
        }
        waiting = []
    }

    private func write(_ notes: [Note]) throws {
        var lines = Data()
        for note in notes {
            // The line break comes first, so a line cut short can't spoil the next one.
            lines.append(0x0A)
            lines.append(try JSONEncoder().encode(note))
        }
        if !FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var marked = folder
            try marked.setResourceValues(values)
            try Data().write(to: file)
        }
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: lines)
    }
}

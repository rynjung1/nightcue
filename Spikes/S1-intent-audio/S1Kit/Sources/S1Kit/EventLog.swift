import Foundation
import Observation

/// The list of events: in memory for the screen, and in one file that survives a kill.
///
/// The file keeps the default protection, so it can be written while the phone is locked. Its folder
/// is left out of backups.
@MainActor
@Observable
public final class EventLog {
    public private(set) var entries: [Entry] = []
    /// Events that could not be written yet, for example before the first unlock after a restart.
    public private(set) var unsaved = 0
    /// The file is there but could not be read, so the screen misses its events. Nothing is overwritten.
    public private(set) var couldNotRead = false

    @ObservationIgnored private var waiting = Data()
    @ObservationIgnored private let folder: URL
    @ObservationIgnored let file: URL

    public init(folder: URL = .applicationSupportDirectory.appending(path: "S1Log")) {
        self.folder = folder
        file = folder.appending(path: "events.jsonl")
        try? prepareFolder()
        load()
    }

    public func add(_ event: Event, at time: Date = Date()) {
        let entry = Entry(time: time, event: event)
        entries.append(entry)
        guard let line = try? JSONEncoder().encode(entry) else { return }
        // The line break comes first, so a line cut short by a kill can't spoil the next one.
        waiting.append(0x0A)
        waiting.append(line)
        unsaved += 1
        do {
            try write(waiting)
            waiting = Data()
            unsaved = 0
        } catch {
            // Tried again with the next event, at most a second later.
        }
    }

    /// Deletes every event, in memory and on disk. Throws if the file is still there.
    public func deleteAll() throws {
        if FileManager.default.fileExists(atPath: folder.path) {
            try FileManager.default.removeItem(at: folder)
        }
        entries = []
        waiting = Data()
        unsaved = 0
        couldNotRead = false
    }

    private func prepareFolder() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var marked = folder
        try marked.setResourceValues(values)
    }

    private func write(_ data: Data) throws {
        if !FileManager.default.fileExists(atPath: file.path) {
            try prepareFolder()
            try Data().write(to: file, options: .withoutOverwriting)
        }
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: data)
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        guard let data = try? Data(contentsOf: file) else {
            couldNotRead = true
            return
        }
        let decoder = JSONDecoder()
        entries = data.split(separator: 0x0A).compactMap {
            try? decoder.decode(Entry.self, from: Data($0))
        }
    }
}

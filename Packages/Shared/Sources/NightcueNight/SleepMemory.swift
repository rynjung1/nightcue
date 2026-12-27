import Foundation

/// A sleep that nights were started for. The last one is remembered, to tell whether the next start continues it.
public struct SleepStart: Codable, Equatable, Sendable {
    /// The sleep's `plan.night`.
    public var night: Date
    /// When its first night started.
    public var start: Date
    /// Start and end of the study day whose sessions it is planned from. Without both, they follow from `night`.
    public var dayStart: Date?
    /// The end that belongs to ``dayStart``.
    public var dayEnd: Date?
    /// When the latest night of this sleep started, if nobody has ended it. If iOS closed the app during that
    /// night, a new start of the app knows from this that someone may be asleep.
    public var openNight: Date?
    /// The `plan.night` of the latest record that was deleted because nobody could read it. How much cue time
    /// that night had used is lost with it, so it gets no more. Every later sleep keeps this date. Also set at a
    /// start whose record may have been deleted without this: a sleep that this memory knows has no record, the
    /// record was planned without cues, or there is none and this memory couldn't be read.
    public var removedNight: Date?

    /// Creates a sleep from its parts.
    public init(
        night: Date, start: Date, dayStart: Date? = nil, dayEnd: Date? = nil,
        openNight: Date? = nil,
        removedNight: Date? = nil
    ) {
        self.night = night
        self.start = start
        self.dayStart = dayStart
        self.dayEnd = dayEnd
        self.openNight = openNight
        self.removedNight = removedNight
    }
}

/// Where the last ``SleepStart`` is kept, so that it survives a closed app. If it throws, the night goes on.
public struct SleepMemory: Sendable {
    /// Returns what was saved last; nil if nothing was.
    public let load: @Sendable () async throws -> SleepStart?
    /// Replaces what was saved last.
    public let save: @Sendable (SleepStart) async throws -> Void

    /// Creates the way to the memory. Reads and writes nothing.
    ///
    /// - Parameters:
    ///   - load: Returns what was saved last; nil if nothing was.
    ///   - save: Replaces it.
    public init(
        load: @escaping @Sendable () async throws -> SleepStart?,
        save: @escaping @Sendable (SleepStart) async throws -> Void
    ) {
        self.load = load
        self.save = save
    }

    /// Creates a memory in this file. Reads and writes nothing yet.
    ///
    /// The file needs a folder of its own, as ``save`` leaves that whole folder out of backups. It makes the
    /// folder if it is missing, marks it, and only then replaces the file in one step, also a damaged one.
    /// ``load`` throws if the file is there but can't be read. The file gets the default protection, so that it
    /// can be written while the phone is locked.
    public init(file: URL) {
        self.init(load: { try Self.read(file) }, save: { try Self.write($0, to: file) })
    }

    private static func read(_ file: URL) throws -> SleepStart? {
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
        return try JSONDecoder().decode(SleepStart.self, from: data)
    }

    private static func write(_ sleep: SleepStart, to file: URL) throws {
        let data = try JSONEncoder().encode(sleep)
        let folder = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #if canImport(Darwin)
        // Before anything is written: a mark that fails must not leave the time of a sleep to the next backup.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var marked = folder
        try marked.setResourceValues(values)
        #endif
        try data.write(to: file, options: .atomic)
    }
}

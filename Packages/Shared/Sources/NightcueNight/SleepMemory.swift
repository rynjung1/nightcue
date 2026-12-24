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

    /// Creates a sleep from its parts.
    public init(night: Date, start: Date, dayStart: Date? = nil, dayEnd: Date? = nil) {
        self.night = night
        self.start = start
        self.dayStart = dayStart
        self.dayEnd = dayEnd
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
    /// ``load`` throws if the file is there but can't be read. ``save`` makes the folder if it is missing,
    /// replaces the file in one step, also a damaged one, and keeps it out of backups. The file gets the default
    /// protection, so that it can be written while the phone is locked.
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
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
        #if canImport(Darwin)
        // Each time, as the mark goes with the file that was replaced.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var file = file
        try file.setResourceValues(values)
        #endif
    }
}

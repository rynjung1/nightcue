import Foundation

/// A sleep that nights were started for. The last one is remembered, to tell whether the next start continues it.
public struct SleepStart: Codable, Equatable, Sendable {
    /// The sleep's `plan.night`.
    public var night: Date
    /// When its first night started.
    public var start: Date

    /// Creates a sleep from its parts.
    public init(night: Date, start: Date) {
        self.night = night
        self.start = start
    }
}

/// Where the last ``SleepStart`` is kept, so that it survives a closed app. If it throws, the night goes on.
public struct SleepMemory: Sendable {
    let load: @Sendable () async throws -> SleepStart?
    let save: @Sendable (SleepStart) async throws -> Void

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
}

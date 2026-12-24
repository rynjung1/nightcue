import Foundation

/// What the ``NightCoordinator`` remembers of the last sleep, to tell whether the next start continues it.
public struct SleepStart: Codable, Equatable, Sendable {
    /// The sleep's `plan.night`.
    public var night: Date
    /// When its first night started.
    public var start: Date
    /// The sessions that its plan was made from.
    public var sessions: Set<UUID>
    /// The planner's own cue time for that plan, before anything was taken off.
    public var plannedCueTime: TimeInterval
    /// How many cues the night's record had when that plan was made. Only with more has it played one.
    public var cuesBefore: Int

    /// Creates a memory from its parts.
    public init(
        night: Date, start: Date, sessions: Set<UUID>, plannedCueTime: TimeInterval, cuesBefore: Int
    ) {
        self.night = night
        self.start = start
        self.sessions = sessions
        self.plannedCueTime = plannedCueTime
        self.cuesBefore = cuesBefore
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

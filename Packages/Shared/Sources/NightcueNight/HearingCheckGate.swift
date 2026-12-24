import NightcueCore

/// The only way to the hearing check for the rest of the app. It is open only while Start Night is, and it
/// keeps the level that the night needs.
actor HearingCheckGate: HearingCheck {
    /// What a completed check found, and where its sound came from.
    struct Result {
        var ceiling: DBFS
        var source: SoundSource
        /// When the answer came.
        var time: ContinuousClock.Instant
    }

    /// How long a level counts. Later the room or the earbuds may sound different.
    private static let lifetime = Duration.seconds(30 * 60)

    private let check: any HearingCheck
    private let now: @Sendable () -> ContinuousClock.Instant
    private var isOpen = false
    private var result: Result?
    /// Where the last check that began plays.
    private var source: SoundSource?
    private var cancellations = 0
    /// For `begin` and `heard`, so that a level always goes with the source of its own check.
    private let turns = Turns()

    init(check: any HearingCheck, now: @escaping @Sendable () -> ContinuousClock.Instant) {
        self.check = check
        self.now = now
    }

    /// Starts a check, and forgets the level of the one before. Throws
    /// ``NightCoordinatorError/hearingCheckNotAllowed``, with nothing playing, while the gate is closed or
    /// if it closed before the check had begun. Throws `CancellationError` if `cancel()` came before that.
    func begin(signature: SignatureID, source: SoundSource) async throws {
        guard isOpen else { throw NightCoordinatorError.hearingCheckNotAllowed }
        let cancellationsBefore = cancellations
        await turns.take()
        defer { turns.pass() }
        result = nil
        self.source = nil
        guard isOpen else { throw NightCoordinatorError.hearingCheckNotAllowed }
        guard cancellations == cancellationsBefore else { throw CancellationError() }
        do {
            try await check.begin(signature: signature, source: source)
        } catch {
            throw isOpen ? error : NightCoordinatorError.hearingCheckNotAllowed
        }
        guard isOpen else {
            await check.cancel()
            throw NightCoordinatorError.hearingCheckNotAllowed
        }
        guard cancellations == cancellationsBefore else {
            await check.cancel()
            throw CancellationError()
        }
        self.source = source
    }

    /// Ends the check, and keeps its level for the night.
    func heard() async throws -> DBFS {
        await turns.take()
        defer { turns.pass() }
        let level = try await check.heard()
        guard isOpen, let source else { throw HearingCheckError.notRunning }
        result = Result(ceiling: level, source: source, time: now())
        return level
    }

    func cancel() async {
        cancellations += 1
        await check.cancel()
    }

    /// Allows checks from now on. Starts nothing.
    func open() {
        isOpen = true
    }

    /// Refuses new checks, forgets the level and cancels a check that runs. When this returns, no check
    /// sounds or is still on its way.
    func close() async {
        isOpen = false
        result = nil
        await check.cancel()
        // Those on their way see that the gate is closed, and end in silence.
        await turns.take()
        turns.pass()
    }

    /// Closes the gate and hands out the level, which can't be used again. Without a level, or with one that
    /// is too old, this returns nil and does nothing else.
    func closeForNight() async -> Result? {
        guard let result, now() - result.time <= Self.lifetime else { return nil }
        await close()
        return result
    }
}

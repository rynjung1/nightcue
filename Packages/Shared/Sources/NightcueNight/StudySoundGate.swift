import NightcueCore

/// The only way to the study sound for the rest of the app. It can be closed around a night. In a new start of
/// the app it is careful: iOS may have closed the app during a night, and someone may still be asleep.
actor StudySoundGate: StudySoundPlayer {
    private let player: any StudySoundPlayer
    private let ledger: StudySoundLedger
    /// The number of this gate in the ledger.
    private let number: Int
    private let now: @Sendable () -> ContinuousClock.Instant
    private let noNightIsOpen: @Sendable () async -> Bool
    private var isOpen = true
    /// Whether an earlier start of the app may have left a night open.
    private var isCareful = true
    /// How often the sound was stopped. A start that sees this change while it waits for the memory is refused.
    private var stops = 0
    /// Starts that wait until the memory has said whether a night is open.
    private var waitingForMemory: [CheckedContinuation<Bool, Never>] = []

    /// How long ``close()`` waits for the player, which should answer within 5 seconds.
    private static let longestWait = Duration.seconds(10)

    /// How long a start may wait for the memory. After that nobody expects its sound any more: iOS may have
    /// suspended the app, and it is hours later.
    private static let longestReading = Duration.seconds(5)

    /// - Parameters:
    ///   - ledger: The one ledger of this player.
    ///   - now: A clock that also runs while the phone sleeps.
    ///   - noNightIsOpen: Asks the memory. It is called before a loop starts, and may take its time.
    init(
        player: any StudySoundPlayer, ledger: StudySoundLedger,
        now: @escaping @Sendable () -> ContinuousClock.Instant,
        noNightIsOpen: @escaping @Sendable () async -> Bool
    ) {
        self.player = player
        self.ledger = ledger
        number = ledger.addGate()
        self.now = now
        self.noNightIsOpen = noNightIsOpen
    }

    var isPlaying: Bool { get async { await player.isPlaying } }

    /// Starts a loop. Throws ``NightCoordinatorError/studySoundNotAllowed``, with nothing playing, while
    /// the gate is closed, if it closed or was stopped before the loop had started, if someone may be asleep
    /// since an earlier start of the app, or if it took more than 5 seconds to find that out.
    func start(signature: SignatureID, mode: ListeningMode) async throws {
        guard isOpen else { throw NightCoordinatorError.studySoundNotAllowed }
        let stopsBefore = stops
        let began = now()
        // Not on its way yet: nothing may wait for a memory that hangs.
        guard await isAllowedByMemory(), isOpen, stops == stopsBefore,
            now() - began <= Self.longestReading
        else { throw NightCoordinatorError.studySoundNotAllowed }
        // No `await` since the checks, or the gate could close in between and not know of this start.
        let start = ledger.begin(for: number)
        defer { ledger.answered() }
        do {
            try await player.start(signature: signature, mode: mode)
        } catch {
            if ledger.failed(start) == .silence { await player.stop() }
            throw isOpen ? error : NightCoordinatorError.studySoundNotAllowed
        }
        // A stop may have reached the player before this start did.
        let verdict = ledger.succeeded(start)
        if verdict == .silence { await player.stop() }
        guard verdict == .counts else { throw NightCoordinatorError.studySoundNotAllowed }
    }

    /// Stops the loop. A start that is still going is refused, or it could play after this. A loop that a later
    /// gate has started goes on.
    func stop() async {
        refuseThoseWaiting()
        if ledger.stop(for: number) { await player.stop() }
    }

    /// Refuses new starts and stops the loop. When this returns true, nothing plays, waits for headphones, or
    /// is still on its way. Returns false if the player hasn't answered everything after 10 seconds: then a loop
    /// may still come, and is silenced as soon as it does.
    func close() async -> Bool {
        isOpen = false
        refuseThoseWaiting()
        // Always, not only if something plays: a loop that waits for other headphones looks silent.
        ledger.beginStoppingAll()
        // In its own task, as it may hang too.
        Task { [player, ledger] in
            await player.stop()
            ledger.answered()
        }
        return await ledger.waitForAnswers(atMost: Self.longestWait)
    }

    /// Allows starts again. Starts nothing.
    func open() {
        isOpen = true
    }

    /// The user is awake, or was at the last start of a night. So the memory isn't asked any more.
    func trust() {
        isCareful = false
        answerThoseWaiting(true)
    }

    private func refuseThoseWaiting() {
        stops += 1
        answerThoseWaiting(false)
    }

    private func isAllowedByMemory() async -> Bool {
        guard isCareful else { return true }
        if waitingForMemory.isEmpty {
            // Its own task, so that a start can be answered without it.
            Task {
                if await noNightIsOpen() { trust() } else { answerThoseWaiting(false) }
            }
        }
        return await withCheckedContinuation { waitingForMemory.append($0) }
    }

    private func answerThoseWaiting(_ isAllowed: Bool) {
        for waiter in waitingForMemory { waiter.resume(returning: isAllowed) }
        waitingForMemory = []
    }
}

import NightcueCore

/// The only way to the study sound for the rest of the app. It can be closed around a night. In a new start of
/// the app it is careful: iOS may have closed the app during a night, and someone may still be asleep.
actor StudySoundGate: StudySoundPlayer {
    private let player: any StudySoundPlayer
    private let noNightIsOpen: @Sendable () async -> Bool
    private var isOpen = true
    /// Whether an earlier start of the app may have left a night open.
    private var isCareful = true
    /// How often the sound was stopped. A start that sees this change is refused.
    private var stops = 0
    /// Starts that the player has not answered yet, and that nobody has stopped.
    private var wantedStarts = 0
    /// Whether a start has succeeded, and neither a stop nor a start that failed came after it.
    private var isLoopWanted = false
    /// Starts that wait until the memory has said whether a night is open.
    private var waitingForMemory: [CheckedContinuation<Bool, Never>] = []
    /// Starts that the player has not answered yet.
    private var pending = 0
    private var waitingForStarts: [CheckedContinuation<Void, Never>] = []

    /// - Parameter noNightIsOpen: Asks the memory. It is called before a loop starts, and may take its time.
    init(player: any StudySoundPlayer, noNightIsOpen: @escaping @Sendable () async -> Bool) {
        self.player = player
        self.noNightIsOpen = noNightIsOpen
    }

    var isPlaying: Bool { get async { await player.isPlaying } }

    /// Starts a loop. Throws ``NightCoordinatorError/studySoundNotAllowed``, with nothing playing, while
    /// the gate is closed, if it closed or was stopped before the loop had started, or if someone may be
    /// asleep since an earlier start of the app.
    func start(signature: SignatureID, mode: ListeningMode) async throws {
        guard isOpen else { throw NightCoordinatorError.studySoundNotAllowed }
        // Not on its way yet: nothing may wait for a memory that hangs.
        let stopsBefore = stops
        guard await isAllowedByMemory(), isOpen, stops == stopsBefore else {
            throw NightCoordinatorError.studySoundNotAllowed
        }
        pending += 1
        wantedStarts += 1
        defer { startIsOver() }
        do {
            try await player.start(signature: signature, mode: mode)
        } catch {
            if stops == stopsBefore {
                wantedStarts -= 1
                // The loop before it is gone too.
                isLoopWanted = false
            }
            throw isOpen ? error : NightCoordinatorError.studySoundNotAllowed
        }
        // The stop may have reached the player before this start did.
        guard isOpen, stops == stopsBefore else {
            // A later start that is still wanted goes on.
            if wantedStarts == 0, !isLoopWanted { await player.stop() }
            throw NightCoordinatorError.studySoundNotAllowed
        }
        wantedStarts -= 1
        isLoopWanted = true
    }

    /// Stops the loop. A start that is still going is refused, or it could play after this.
    func stop() async {
        refuseStartsSoFar()
        await player.stop()
    }

    /// Refuses new starts and stops the loop. When this returns, nothing plays, waits for headphones, or
    /// is still on its way.
    func close() async {
        isOpen = false
        refuseStartsSoFar()
        // Always, not only if something plays: a loop that waits for other headphones looks silent.
        await player.stop()
        if pending > 0 {
            await withCheckedContinuation { waitingForStarts.append($0) }
        }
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

    private func refuseStartsSoFar() {
        stops += 1
        wantedStarts = 0
        isLoopWanted = false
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

    private func startIsOver() {
        pending -= 1
        guard pending == 0 else { return }
        for waiter in waitingForStarts { waiter.resume() }
        waitingForStarts = []
    }
}

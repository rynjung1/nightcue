import NightcueCore

/// The only way to the study sound for the rest of the app. It can be closed around a night.
actor StudySoundGate: StudySoundPlayer {
    private let player: any StudySoundPlayer
    private var isOpen = true
    /// Starts that the player has not answered yet.
    private var pending = 0
    private var waitingForStarts: [CheckedContinuation<Void, Never>] = []

    init(player: any StudySoundPlayer) {
        self.player = player
    }

    var isPlaying: Bool { get async { await player.isPlaying } }

    /// Starts a loop. Throws ``NightCoordinatorError/studySoundNotAllowed``, with nothing playing, while
    /// the gate is closed or if it closed before the loop had started.
    func start(signature: SignatureID, mode: ListeningMode) async throws {
        guard isOpen else { throw NightCoordinatorError.studySoundNotAllowed }
        pending += 1
        defer { startIsOver() }
        do {
            try await player.start(signature: signature, mode: mode)
        } catch {
            throw isOpen ? error : NightCoordinatorError.studySoundNotAllowed
        }
        guard isOpen else {
            await player.stop()
            throw NightCoordinatorError.studySoundNotAllowed
        }
    }

    func stop() async {
        await player.stop()
    }

    /// Refuses new starts and stops the loop. When this returns, nothing plays, waits for headphones, or
    /// is still on its way.
    func close() async {
        isOpen = false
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

    private func startIsOver() {
        pending -= 1
        guard pending == 0 else { return }
        for waiter in waitingForStarts { waiter.resume() }
        waitingForStarts = []
    }
}

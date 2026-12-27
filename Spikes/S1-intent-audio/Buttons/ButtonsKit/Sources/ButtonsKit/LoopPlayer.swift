import AVFAudio

/// S1's soft loop: over other audio, through headphones only, and for 60 s at most. Only for the app's
/// process.
@MainActor
final class LoopPlayer {
    static let shared = LoopPlayer()
    static let limit: TimeInterval = 60

    private var player: AVAudioPlayer?
    private var timer: Task<Void, Never>?

    private init() {
        observe(AVAudioSession.routeChangeNotification) {
            if !Self.hasHeadphones { $0.end(.headphonesGone) }
        }
        observe(AVAudioSession.interruptionNotification) { $0.end(.interrupted) }
        observe(AVAudioSession.mediaServicesWereResetNotification) { $0.end(.interrupted) }
    }

    /// Returns once the sound is heard to move or has failed, within about 2 s.
    func start() async -> Outcome {
        if let player, player.isPlaying { return .playsAlready }
        silence()
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            // Only an active session shows where the sound would go.
            try session.setActive(true)
            guard Self.hasHeadphones else {
                silence()
                return .noHeadphones
            }
            let new = try AVAudioPlayer(data: PulseSound.wav())
            // The player counts this itself, so the sound ends even if no code of ours runs.
            new.numberOfLoops = Int(Self.limit / PulseSound.loopLength) - 1
            guard new.play() else {
                silence()
                return .failed
            }
            player = new
            timer = Task {
                try? await Task.sleep(for: .seconds(Self.limit), clock: .continuous)
                if !Task.isCancelled { end(.limit) }
            }
            // A task of its own, so that a cancelled action doesn't cut the wait short.
            return await Task { await confirm(new) }.value
        } catch {
            silence()
        }
        return .failed
    }

    /// `play()` alone doesn't show that anything sounds, so this waits for the position to move.
    private func confirm(_ new: AVAudioPlayer) async -> Outcome {
        for _ in 0..<100 {
            guard player === new else { return .stoppedWhileStarting }
            if new.currentTime > 0 { return .started }
            try? await Task.sleep(for: .milliseconds(20))
        }
        guard player === new else { return .stoppedWhileStarting }
        silence()
        return .failed
    }

    func stop() -> Outcome {
        let wasPlaying = player?.isPlaying == true
        silence()
        return wasPlaying ? .stopped : .nothingPlayed
    }

    private func end(_ end: End) {
        guard player != nil else { return }
        silence()
        Task { await NoteLog.shared.add(.ended(end)) }
    }

    private func silence() {
        timer?.cancel()
        timer = nil
        player?.stop()
        player = nil
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    private static var hasHeadphones: Bool {
        #if targetEnvironment(simulator)
        // It has no headphones, only the Mac's sound.
        true
        #else
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        let kinds: [AVAudioSession.Port] = [.headphones, .bluetoothA2DP, .bluetoothLE]
        return !outputs.isEmpty && outputs.allSatisfy { kinds.contains($0.portType) }
        #endif
    }

    /// For as long as the process lives.
    private func observe(
        _ name: Notification.Name, then: @escaping @MainActor @Sendable (LoopPlayer) -> Void
    ) {
        _ = NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
            [weak self] _ in
            MainActor.assumeIsolated { if let self { then(self) } }
        }
    }
}

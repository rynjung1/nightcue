import AVFAudio
import Foundation

/// Plays the loop. Only `start` makes sound: nothing in here starts it again after a stop.
@MainActor
public final class LoopPlayer {
    private let log: EventLog
    private var player: AVAudioPlayer?
    private var lastPosition: TimeInterval?

    public init(log: EventLog) {
        self.log = log
    }

    /// Starts the loop, and returns once it is heard to move or has failed, within about 2 s.
    public func start(_ requester: Requester) async {
        let requested = ContinuousClock.now
        log.add(.startRequested(requester))
        if let player {
            if player.isPlaying {
                log.add(.alreadyPlaying)
                return
            }
            stop(.restart)
        }

        var step = Step.setCategory
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            step = .activate
            try session.setActive(true)
            step = .makeSound
            let new = try AVAudioPlayer(data: PulseSound.wav())
            new.numberOfLoops = -1
            step = .play
            guard new.play() else {
                log.add(.failed(.play, code: 0))
                return
            }
            player = new
            lastPosition = nil
            // A task of its own, so that a cancelled intent doesn't cut the wait short.
            await Task { await confirm(new, requested: requested) }.value
        } catch {
            log.add(.failed(step, code: (error as NSError).code))
        }
    }

    /// Stops the loop. Does nothing if there is none.
    public func stop(_ cause: StopCause) {
        guard let player else { return }
        player.stop()
        self.player = nil
        lastPosition = nil
        log.add(.soundStopped(cause))
        // After an interruption iOS has already deactivated the session.
        guard cause != .interruption, cause != .mediaServicesReset else { return }
        do {
            try AVAudioSession.sharedInstance().setActive(false)
        } catch {
            log.add(.failed(.deactivate, code: (error as NSError).code))
        }
    }

    /// True if the loop's position moved since the last call. To be called once a second.
    func checkRuns() -> Bool {
        guard let player else { return false }
        guard player.isPlaying else {
            stop(.playerStopped)
            return false
        }
        let position = player.currentTime
        defer { lastPosition = position }
        return position != (lastPosition ?? 0)
    }

    /// `play()` returning true doesn't show that anything sounds, so wait for the position to move.
    private func confirm(_ new: AVAudioPlayer, requested: ContinuousClock.Instant) async {
        for _ in 0..<100 {
            guard player === new else { return }
            if new.currentTime > 0 {
                let delay = ContinuousClock.now - requested
                log.add(.soundStarted(after: delay / .seconds(1)))
                return
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
        guard player === new else { return }
        log.add(.failed(.play, code: 0))
        stop(.playerStopped)
    }
}

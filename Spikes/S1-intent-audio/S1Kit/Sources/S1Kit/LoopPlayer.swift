import AVFAudio
import Foundation

/// Plays the loop. Only `start` makes sound: nothing in here starts it again after a stop.
@MainActor
public final class LoopPlayer {
    /// A loop ends this long after its start, so that a forgotten automation can't play on.
    public static let limit = Duration.seconds(20 * 60)

    private struct Loop {
        let player: AVAudioPlayer
        let deadline: ContinuousClock.Instant
        let timer: Task<Void, Never>
        var lastPosition: TimeInterval = 0
    }

    private let log: EventLog
    private let limit: Duration
    private let makePlayer: () throws -> AVAudioPlayer
    private let setActive: (Bool) throws -> Void
    private var loop: Loop?

    public convenience init(log: EventLog) {
        self.init(log: log, limit: Self.limit)
    }

    /// Tests pass in a short limit, and players and activations that fail.
    init(
        log: EventLog, limit: Duration,
        makePlayer: @escaping () throws -> AVAudioPlayer = {
            try AVAudioPlayer(data: PulseSound.wav())
        },
        setActive: @escaping (Bool) throws -> Void = {
            try AVAudioSession.sharedInstance().setActive($0)
        }
    ) {
        self.log = log
        self.limit = limit
        self.makePlayer = makePlayer
        self.setActive = setActive
    }

    /// Starts the loop, and returns once it is heard to move or has failed, within about 2 s.
    /// While the loop plays, a start changes nothing, not even when it ends.
    public func start(_ requester: Requester) async {
        let requested = ContinuousClock.now
        log.add(.startRequested(requester))
        stopIfDue()
        if let loop {
            if loop.player.isPlaying {
                log.add(.alreadyPlaying)
                return
            }
            stop(.restart)
        }

        var step = Step.setCategory
        do {
            try AVAudioSession.sharedInstance().setCategory(
                .playback, mode: .default, options: [.mixWithOthers])
            step = .activate
            try setActive(true)
            step = .makeSound
            let new = try makePlayer()
            new.numberOfLoops = Self.plays(within: limit) - 1
            step = .play
            guard new.play() else {
                log.add(.failed(.play, code: 0))
                deactivate()
                return
            }
            loop = Loop(player: new, deadline: .now + limit, timer: timer(for: new))
            // A task of its own, so that a cancelled intent doesn't cut the wait short.
            await Task { await confirm(new, requested: requested) }.value
        } catch {
            log.add(.failed(step, code: (error as NSError).code))
            if step == .makeSound { deactivate() }
        }
    }

    /// Stops the loop. Does nothing if there is none.
    public func stop(_ cause: StopCause) {
        guard let loop else { return }
        loop.timer.cancel()
        loop.player.stop()
        self.loop = nil
        log.add(.soundStopped(cause))
        // After an interruption iOS has already deactivated the session.
        if cause != .interruption, cause != .mediaServicesReset { deactivate() }
    }

    /// True if the loop's position moved since the last call. To be called once a second.
    func checkRuns() -> Bool {
        stopIfDue()
        guard let loop else { return false }
        guard loop.player.isPlaying else {
            stop(.playerStopped)
            return false
        }
        let position = loop.player.currentTime
        self.loop?.lastPosition = position
        return position != loop.lastPosition
    }

    /// How often the sound plays to fill the limit. The player counts this itself, so the loop ends
    /// even if no code of ours runs.
    static func plays(within limit: Duration) -> Int {
        max(1, Int((limit / .seconds(PulseSound.loopLength)).rounded(.up)))
    }

    /// Ends the loop at its deadline. The clock goes on while the app is suspended, so a loop that was
    /// suspended with it is stopped as soon as the app runs again.
    private func timer(for player: AVAudioPlayer) -> Task<Void, Never> {
        Task { [weak self, limit] in
            try? await Task.sleep(for: limit, clock: .continuous)
            guard let self, !Task.isCancelled, loop?.player === player else { return }
            stop(.timeLimit)
        }
    }

    private func stopIfDue() {
        if let loop, ContinuousClock.now >= loop.deadline { stop(.timeLimit) }
    }

    private func deactivate() {
        do {
            try setActive(false)
        } catch {
            log.add(.failed(.deactivate, code: (error as NSError).code))
        }
    }

    /// `play()` returning true doesn't show that anything sounds, so wait for the position to move.
    private func confirm(_ new: AVAudioPlayer, requested: ContinuousClock.Instant) async {
        for _ in 0..<100 {
            guard loop?.player === new else { return }
            if new.currentTime > 0 {
                let delay = ContinuousClock.now - requested
                log.add(.soundStarted(after: delay / .seconds(1)))
                return
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
        guard loop?.player === new else { return }
        log.add(.failed(.play, code: 0))
        stop(.playerStopped)
    }
}

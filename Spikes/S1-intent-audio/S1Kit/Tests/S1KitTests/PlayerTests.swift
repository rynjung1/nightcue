import AVFAudio
import Foundation
import S1PackageIntent
import Testing

@testable import S1Kit

struct SoundTests {
    @Test func peakIsAtMostMinus30() {
        let peak = PulseSound.samples().map { abs(Double($0)) }.max() ?? 0
        let level = 20 * log10(peak / Double(Int16.max))
        #expect(level <= -30)
        #expect(level > -32)
    }

    @Test func startsAndEndsInSilence() {
        let samples = PulseSound.samples()
        #expect(samples.first == 0)
        #expect(samples.last == 0)
    }
}

private final class RefusingPlayer: AVAudioPlayer {
    override func play() -> Bool { false }
}

/// Says that it plays, but its position stays at 0.
private final class StuckPlayer: AVAudioPlayer {
    override func play() -> Bool { true }
    override var currentTime: TimeInterval {
        get { 0 }
        set {}
    }

    static func make() -> Result<StuckPlayer, any Error> {
        Result { try StuckPlayer(data: PulseSound.wav()) }
    }
}

/// These share the simulator's one audio session, so they run one after another.
@MainActor
@Suite(.serialized)
struct PlayerTests {
    let log = EventLog(folder: URL.temporaryDirectory.appending(path: UUID().uuidString))

    /// The log's events, with every delay set to 0 so that lists can be compared.
    private var events: [Event] {
        log.entries.map {
            if case .soundStarted = $0.event { .soundStarted(after: 0) } else { $0.event }
        }
    }

    @Test func startsOnceAndStops() async throws {
        let player = LoopPlayer(log: log)
        await player.start(.appIntent)
        await player.start(.packageIntent)
        try await Task.sleep(for: .milliseconds(200))
        #expect(player.checkRuns())
        #expect(AVAudioSession.sharedInstance().category == .playback)
        #expect(AVAudioSession.sharedInstance().categoryOptions.contains(.mixWithOthers))
        player.stop(.stopIntent)
        #expect(!player.checkRuns())

        // The whole list, so that a failure to deactivate shows.
        #expect(
            events == [
                .startRequested(.appIntent), .soundStarted(after: 0),
                .startRequested(.packageIntent), .alreadyPlaying, .soundStopped(.stopIntent),
            ])
    }

    @Test func endsAtTheLimitWithoutABeat() async throws {
        let player = LoopPlayer(log: log, limit: .seconds(2))
        await player.start(.appIntent)
        try await Task.sleep(for: .seconds(1))
        await player.start(.appIntent)  // must not extend the loop
        #expect(!events.contains(.soundStopped(.timeLimit)))
        try await Task.sleep(for: .seconds(1.5))
        let once: [Event] = [
            .startRequested(.appIntent), .soundStarted(after: 0),
            .startRequested(.appIntent), .alreadyPlaying, .soundStopped(.timeLimit),
        ]
        #expect(events == once)

        // A new start gets the whole time again.
        await player.start(.button)
        try await Task.sleep(for: .seconds(1.5))
        #expect(player.checkRuns())
        try await Task.sleep(for: .seconds(1))
        #expect(!player.checkRuns())
        #expect(
            events == once + [
                .startRequested(.button), .soundStarted(after: 0), .soundStopped(.timeLimit),
            ])
    }

    @Test func aStoppedLoopLeavesNoTimerForTheNext() async throws {
        let player = LoopPlayer(log: log, limit: .seconds(2))
        await player.start(.button)
        try await Task.sleep(for: .seconds(1))
        player.stop(.button)
        await player.start(.button)
        try await Task.sleep(for: .seconds(1.4))
        #expect(player.checkRuns())
        player.stop(.button)
    }

    @Test func thePlayerItselfEndsAfterTwentyMinutes() async {
        #expect(LoopPlayer.limit == .seconds(1200))
        #expect(Double(LoopPlayer.plays(within: LoopPlayer.limit)) * PulseSound.loopLength == 1200)
        let made = StuckPlayer.make()
        let player = LoopPlayer(log: log, limit: LoopPlayer.limit, makePlayer: { try made.get() })
        await player.start(.button)
        #expect((try? made.get())?.numberOfLoops == 799)
    }

    @Test(arguments: [Step.activate, .makeSound, .play])
    func aFailedStartLeavesNoActiveSession(step: Step) async {
        var calls: [Bool] = []
        let player = LoopPlayer(
            log: log, limit: LoopPlayer.limit,
            makePlayer: {
                if step == .makeSound { throw NSError(domain: "test", code: 7) }
                return try RefusingPlayer(data: PulseSound.wav())
            },
            setActive: {
                calls.append($0)
                if step == .activate { throw NSError(domain: "test", code: 7) }
            })
        await player.start(.button)
        #expect(events == [.startRequested(.button), .failed(step, code: step == .play ? 0 : 7)])
        // A failed activation leaves nothing to undo.
        #expect(calls == (step == .activate ? [true] : [true, false]))
    }

    @Test func aPlayerThatNeverMovesLeavesNoActiveSession() async {
        var calls: [Bool] = []
        let player = LoopPlayer(
            log: log, limit: LoopPlayer.limit, makePlayer: { try StuckPlayer.make().get() },
            setActive: { calls.append($0) })
        await player.start(.button)
        #expect(
            events == [
                .startRequested(.button), .failed(.play, code: 0), .soundStopped(.playerStopped),
            ])
        #expect(calls == [true, false])
    }

    @Test func stopWithoutSoundDoesNothing() {
        LoopPlayer(log: log).stop(.button)
        #expect(log.entries.isEmpty)
    }

    @Test func unpluggingAndInterruptionsStopTheSharedLoopForGood() async throws {
        let spike = Spike.shared
        spike.install()
        let center = NotificationCenter.default
        let unplugged = AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
        let causes: [(Notification.Name, [String: UInt], StopCause)] = [
            (
                AVAudioSession.routeChangeNotification,
                [AVAudioSessionRouteChangeReasonKey: unplugged], .outputUnplugged
            ),
            (
                AVAudioSession.interruptionNotification,
                [AVAudioSessionInterruptionTypeKey: 1], .interruption
            ),
        ]
        for (name, info, cause) in causes {
            _ = try await S1StartFromPackageIntent().perform()
            center.post(name: name, object: nil, userInfo: info)
            center.post(
                name: AVAudioSession.interruptionNotification, object: nil,
                userInfo: [AVAudioSessionInterruptionTypeKey: UInt(0)])
            try await Task.sleep(for: .seconds(2.5))
            let events = spike.log.entries.map(\.event)
            #expect(events.contains(.soundStopped(cause)))
            guard
                case .beat(let beat) = events.last(where: {
                    if case .beat = $0 { true } else { false }
                })
            else {
                Issue.record("no beat")
                return
            }
            #expect(!beat.loopRuns)
        }
        let starts = spike.log.entries.filter {
            if case .soundStarted = $0.event { true } else { false }
        }
        #expect(starts.count == causes.count)
        try spike.log.deleteAll()
    }
}

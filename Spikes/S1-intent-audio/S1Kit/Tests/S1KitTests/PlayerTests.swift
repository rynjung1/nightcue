import AVFAudio
import Foundation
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

/// These share the simulator's one audio session, so they run one after another.
@MainActor
@Suite(.serialized)
struct PlayerTests {
    let log = EventLog(folder: URL.temporaryDirectory.appending(path: UUID().uuidString))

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

        let events = log.entries.map(\.event)
        try #require(events.count >= 5)
        #expect(events[0] == .startRequested(.appIntent))
        guard case .soundStarted = events[1] else {
            Issue.record("no sound: \(events[1])")
            return
        }
        #expect(
            events[2...4] == [
                .startRequested(.packageIntent), .alreadyPlaying, .soundStopped(.stopIntent),
            ])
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

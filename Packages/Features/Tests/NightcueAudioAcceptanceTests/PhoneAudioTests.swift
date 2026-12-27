import AVFoundation
import Synchronization
import Testing

@testable import NightcueAudio

/// Task 7b: the real session and engine, on the simulator. Every sound here is digital silence.
@Suite(.serialized) struct PhoneAudioTests {
    private let center = NotificationCenter()
    private let phone: PhoneAudio
    private let session = AVAudioSession.sharedInstance()

    init() { phone = PhoneAudio(notifications: center) }

    /// Counts its calls, and shows whether anybody still holds it.
    private final class Silence: Sendable {
        let calls = Atomic(0)
        let mainThreadCalls = Atomic(0)

        func render(_ output: UnsafeMutableBufferPointer<Float>) {
            output.update(repeating: 0)
            calls.add(1, ordering: .relaxed)
            if Thread.isMainThread { mainThreadCalls.add(1, ordering: .relaxed) }
        }
    }

    private func waitForCalls(_ silence: Silence) async throws {
        for _ in 0..<200 where silence.calls.load(ordering: .relaxed) == 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(silence.calls.load(ordering: .relaxed) > 0, "the engine asks for sound")
    }

    @Test func makingItTouchesNothing() throws {
        try session.setCategory(.ambient)
        _ = PhoneAudio(notifications: center)
        #expect(session.category == .ambient)
    }

    /// Other apps go on at their own volume, and Nightcue doesn't appear as the app that plays.
    @Test func studyingLeavesOtherAppsAlone() throws {
        let rate = try phone.activate(.study)
        defer { phone.deactivate() }
        #expect(session.category == .playback)
        #expect(session.categoryOptions.contains(.mixWithOthers))
        #expect(!session.categoryOptions.contains(.duckOthers))
        #expect(!session.categoryOptions.contains(.interruptSpokenAudioAndMixWithOthers))
        #expect(rate == session.sampleRate)
        #expect(session.preferredIOBufferDuration == 0.01, "short, so that a stop is heard soon")
    }

    @Test func outputsAreThoseOfTheRoute() {
        let route = session.currentRoute.outputs.map {
            AudioOutput(type: $0.portType.rawValue, id: $0.uid)
        }
        #expect(phone.outputs() == Set(route))
        // The owner tells the phone's own outputs by these names.
        #expect(AudioOutput(type: AVAudioSession.Port.builtInSpeaker.rawValue, id: "").isBuiltIn)
        #expect(AudioOutput(type: AVAudioSession.Port.builtInReceiver.rawValue, id: "").isBuiltIn)
        #expect(!AudioOutput(type: AVAudioSession.Port.bluetoothA2DP.rawValue, id: "").isBuiltIn)
        #expect(!AudioOutput(type: AVAudioSession.Port.headphones.rawValue, id: "").isBuiltIn)
    }

    /// On the thread that posts it, before the post returns.
    @Test func noticesArriveAtOnce() {
        let notices = Mutex<[AudioNotice]>([])
        phone.observe { notice in notices.withLock { $0.append(notice) } }
        func post(_ name: Notification.Name, _ info: [String: UInt]) -> [AudioNotice] {
            notices.withLock { $0 = [] }
            center.post(name: name, object: session, userInfo: info)
            return notices.withLock { $0 }
        }
        let type = AVAudioSessionInterruptionTypeKey
        #expect(
            post(
                AVAudioSession.interruptionNotification,
                [type: AVAudioSession.InterruptionType.began.rawValue]) == [.interruptionBegan])
        #expect(
            post(
                AVAudioSession.interruptionNotification,
                [type: AVAudioSession.InterruptionType.ended.rawValue]) == [.interruptionEnded])
        // One that can't be read counts as a beginning, the safe side.
        #expect(post(AVAudioSession.interruptionNotification, [:]) == [.interruptionBegan])
        #expect(
            post(
                AVAudioSession.routeChangeNotification,
                [
                    AVAudioSessionRouteChangeReasonKey:
                        AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
                ]) == [.outputIsGone])
        #expect(post(AVAudioSession.mediaServicesWereLostNotification, [:]) == [.servicesReset])
        #expect(post(AVAudioSession.mediaServicesWereResetNotification, [:]) == [.servicesReset])
    }

    @Test func theEngineAsksForSoundUntilTheHalt() async throws {
        // On the real notification center, so that a notice from iOS itself would be seen.
        let phone = PhoneAudio()
        let notices = Mutex<[AudioNotice]>([])
        phone.observe { notice in notices.withLock { $0.append(notice) } }
        weak var released: Silence?
        do {
            let silence = Silence()
            released = silence
            _ = try phone.activate(.study)
            try phone.play(1) { silence.render($0) }
            try await waitForCalls(silence)
            phone.halt()
            let calls = silence.calls.load(ordering: .relaxed)
            try await Task.sleep(for: .milliseconds(300))
            #expect(silence.calls.load(ordering: .relaxed) == calls, "nothing after the halt")
            #expect(silence.mainThreadCalls.load(ordering: .relaxed) == 0)
        }
        #expect(released == nil, "the halt lets go of the sound")
        phone.deactivate()
        // It would cancel the next loop.
        #expect(!notices.withLock { $0.contains(.engineHalted(1)) })
    }

    @Test func itPlaysAgainAfterAHalt() async throws {
        for _ in 0..<3 {
            let silence = Silence()
            _ = try phone.activate(.study)
            try phone.play(1) { silence.render($0) }
            try await waitForCalls(silence)
            phone.halt()
        }
        phone.halt()
        phone.deactivate()
        phone.deactivate()
    }

    /// Its session comes with task 9.
    @Test func theNightIsRefused() {
        #expect(throws: (any Error).self) { try phone.activate(.night) }
    }

    /// Task 8b. The level of a check only counts at night if both have the same session. It is the one that was
    /// tried out in S2.
    @Test func aCheckHasTheSessionOfTheNight() throws {
        let phone = PhoneAudio(notifications: center, permission: { .granted })
        let rate = try phone.activate(.hearingCheck)
        #expect(session.category == .playAndRecord)
        #expect(session.mode == .default, "others change the loudness")
        #expect(
            session.categoryOptions == [.mixWithOthers, .allowBluetoothA2DP, .defaultToSpeaker])
        #expect(session.preferredIOBufferDuration == 0.01)
        #expect(rate == session.sampleRate)
        phone.deactivate()
        // The study sound afterwards has its own again.
        _ = try phone.activate(.study)
        defer { phone.deactivate() }
        #expect(session.category == .playback)
        #expect(session.categoryOptions == .mixWithOthers)
    }

    /// It is allowed to listen, but doesn't.
    @Test func aCheckOpensNoInput() async throws {
        let phone = PhoneAudio(notifications: center, permission: { .granted })
        _ = try phone.activate(.hearingCheck)
        defer {
            phone.halt()
            phone.deactivate()
        }
        let silence = Silence()
        try phone.play(1) { silence.render($0) }
        try await waitForCalls(silence)
        let nodes = try #require(phone.engine).attachedNodes
        #expect(!nodes.contains { $0 is AVAudioInputNode })
    }
}

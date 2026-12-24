import AVFoundation
import Synchronization
import Testing

@testable import S4StudyAudio

/// The real session and `PhoneAudio`, with digital silence only. Whether other apps get lower shows only on
/// the iPhone.
@Suite(.serialized) struct PhoneSessionTests {
    private let phone = PhoneAudio(notifications: NotificationCenter())
    private let mine = PhoneSession()
    private let session = AVAudioSession.sharedInstance()

    private func playSilence() async throws {
        let counter = Counter()
        try phone.play(0) { output in
            output.update(repeating: 0)
            counter.calls.add(1, ordering: .relaxed)
        }
        for _ in 0..<200 where counter.calls.load(ordering: .relaxed) == 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(counter.calls.load(ordering: .relaxed) > 0, "the engine asks for sound")
    }
    private final class Counter: Sendable { let calls = Atomic(0) }

    private func expect(ducks: Bool) {
        #expect(session.category == .playback)
        #expect(session.categoryOptions.contains(.mixWithOthers))
        #expect(session.categoryOptions.contains(.duckOthers) == ducks)
    }

    @Test func wayAOnTheActiveSession() async throws {
        _ = try phone.activate(.study)
        try await playSilence()
        for ducks in [true, false, true, false] {
            try mine.setDucking(ducks)
            expect(ducks: ducks)
        }
        phone.halt()
        try mine.setActive(false)
        phone.deactivate()
    }

    /// `PhoneAudio` isn't told about the switch, and starts a new engine all the same.
    @Test func wayBWithANewEngineEachTime() async throws {
        _ = try phone.activate(.study)
        try await playSilence()
        for ducks in [true, false, true, false] {
            phone.halt()
            try mine.setActive(false)
            try mine.setDucking(ducks)
            try mine.setActive(true)
            try await playSilence()
            expect(ducks: ducks)
        }
        phone.halt()
        try mine.setActive(false)
        phone.deactivate()
    }
}

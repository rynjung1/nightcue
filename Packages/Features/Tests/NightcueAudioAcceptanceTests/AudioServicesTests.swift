import NightcueAudio
import NightcueCore
import Testing

/// Task 7e: what the app shell sees of this module. Without `@testable`, so only what is public counts.
@Suite struct AudioServicesTests {
    /// Two owners would play over each other.
    @Test func thereIsOnePlayerForTheWholeApp() {
        let first = AudioServices.shared.studySound
        let second = AudioServices.shared.studySound
        #expect(first as AnyObject === second as AnyObject)
    }

    @Test func nothingPlaysBeforeAStart() async {
        #expect(await !AudioServices.shared.studySound.isPlaying)
    }

    /// Task 8b.
    @Test func thereIsOneHearingCheckForTheWholeApp() async {
        let first = AudioServices.shared.hearingCheck
        #expect(first as AnyObject === AudioServices.shared.hearingCheck as AnyObject)
        await #expect(throws: HearingCheckError.notRunning) { try await first.heard() }
    }

    /// The app shell explains a refusal, so it has to tell why.
    @Test func theShellCanTellWhyACheckWasRefused() {
        let reasons: [HearingCheckRefusal] = [
            .microphoneNotAllowed, .unsuitableOutput, .outputsChanged,
        ]
        #expect(Set(reasons.map { "\($0)" }).count == 3)
        // Asks nobody, so a test may read it.
        _ = AudioServices.shared.microphonePermission
    }
}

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
}

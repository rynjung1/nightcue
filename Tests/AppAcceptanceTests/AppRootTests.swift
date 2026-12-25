import Foundation
import NightcueCore
import NightcueNight
import NightcueSessions
import Testing

@testable import Nightcue

// Task 14a. What the app itself has: its real store, and the access that the actions from Shortcuts use.
//
// Only on the simulator: these tests write to the app's own data and delete it. On the iPhone that is what Ryan has
// really studied.

#if targetEnvironment(simulator)
@Suite(.serialized) struct AppRootTests {
    /// The way an automation takes: start in one app, another app's stop, and the right stop.
    @Test(.timeLimit(.minutes(1))) func theActionsReachTheAppsOwnStore() async throws {
        let data = await AppRoot.data
        try await data.deleteEverything()
        let begin = Date.now

        try await StartGoogleDocsSession().run(with: AppRoot.access)
        let running = try #require(try await overview(data, since: begin).running)
        #expect(running.app == .googleDocs)
        #expect(running.start.timeIntervalSince(begin) >= -1 && running.start <= .now)
        #expect(running.end == nil)

        try await StopQuizletSession().run(with: AppRoot.access)
        #expect(try await overview(data, since: begin).running?.id == running.id)

        try await StopGoogleDocsSession().run(with: AppRoot.access)
        let after = try await overview(data, since: begin)
        #expect(after.running == nil)
        // Without a loop nothing keeps the app awake to watch the session, so its end isn't taken for sure.
        #expect(after.needsEnd.map(\.id) == [running.id])
        #expect(after.needsEnd.first?.endConfirmed == false)

        // On paper the stop itself is the end, also in silence.
        try await StartPaperSession().run(with: AppRoot.access)
        #expect(try await overview(data, since: begin).running?.app == .paper)
        try await StopPaperSession().run(with: AppRoot.access)
        let last = try await overview(data, since: begin)
        #expect(last.running == nil)
        #expect(last.needsEnd.map(\.id) == [running.id], "only the one from before")

        try await data.deleteEverything()
    }

    /// The access keeps nothing: after a deletion it gets the new store.
    @Test(.timeLimit(.minutes(1))) func theActionsWorkAfterADeletion() async throws {
        let data = await AppRoot.data
        try await StartQuizletSession().run(with: AppRoot.access)
        try await data.deleteEverything()
        let begin = Date.now
        #expect(try await overview(data, since: begin).running == nil)
        try await StartQuizletSession().run(with: AppRoot.access)
        #expect(try await overview(data, since: begin).running?.app == .quizlet)
        try await data.deleteEverything()
    }

    /// Nothing says that it plays while there is no sound, and no night can start without it.
    @Test(.timeLimit(.minutes(1))) func withoutSoundThereIsNoNight() async throws {
        let coordinator = try await AppRoot.data.coordinator()
        await #expect(throws: (any Error).self) {
            try await coordinator.studySound.start(
                signature: SignatureID(rawValue: "sig-01"), mode: .alone)
        }
        #expect(await !coordinator.studySound.isPlaying)
        await #expect(throws: NightCoordinatorError.microphoneNotAllowed) {
            try await coordinator.prepare()
        }
        await #expect(throws: (any Error).self) {
            try await coordinator.startNight(noiseLevel: DBFS(value: -50))
        }
        #expect(await !coordinator.isNightRunning)
    }

    /// In the app's own folder, not in the App Group: there iOS ends an app that holds a file while it is suspended.
    @Test func theDataIsInApplicationSupport() async throws {
        let folder = await AppRoot.folder
        #expect(
            folder.deletingLastPathComponent().standardizedFileURL
                == URL.applicationSupportDirectory.standardizedFileURL)
    }

    private func overview(_ data: AppData, since begin: Date) async throws -> SessionOverview {
        try await data.tracker().overview(
            from: begin.addingTimeInterval(-3_600), to: begin.addingTimeInterval(3_600))
    }
}
#endif

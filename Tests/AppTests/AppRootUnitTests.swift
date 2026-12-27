import Foundation
import NightcueCore
import NightcueNight
import NightcueSessions
import SwiftUI
import Testing
import UIKit

@testable import Nightcue

// Task 14a. Each test has a folder of its own, never the app's.

private let sig = SignatureID(rawValue: "a")

@MainActor @Suite(.timeLimit(.minutes(1))) struct AppRootUnitTests {
    private let folder = FileManager.default.temporaryDirectory.appending(
        path: UUID().uuidString, directoryHint: .isDirectory)

    private func withData(_ body: (AppData) async throws -> Void) async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try await body(AppData(folder: folder, parts: .real(.shared, uptime: AppRoot.uptime)))
    }

    private var exists: Bool { FileManager.default.fileExists(atPath: folder.path) }

    @Test func whatIsMissingNeverPretendsToPlay() async {
        let missing = NotBuiltYet()
        let level = DBFS(value: -50)
        let failure = NotBuiltYet.Failure()
        await #expect(throws: failure) { try await missing.start(signature: sig, mode: .alone) }
        #expect(await !missing.isPlaying)
        await #expect(throws: failure) { try await missing.begin(signature: sig, source: .earbuds) }
        await #expect(throws: failure) { try await missing.heard() }
        await #expect(throws: failure) {
            try await missing.beginNight(source: .earbuds, noiseLevel: level, ceiling: level)
        }
        await #expect(throws: failure) { try await missing.play(signature: sig, level: level) }
        await #expect(throws: failure) { try await missing.lowerCeiling(byDecibels: 1) }
        // They end, so nobody waits for them.
        for await _ in missing.events() {}
        for await _ in missing.micLevels() {}
        for await _ in missing.estimates(mic: missing.micLevels(), lightsOut: .now) {}
    }

    @Test func noNightCanStart() async throws {
        try await withData { data in
            let coordinator = try await data.coordinator()
            await #expect(throws: NightCoordinatorError.microphoneNotAllowed) {
                try await coordinator.prepare()
            }
            #expect(await !coordinator.isNightRunning)
        }
    }

    @Test func onlyAnActiveSceneOpensTheStore() async throws {
        try await withData { data in
            await AppRoot.sceneChanged(to: .background, in: data)
            await AppRoot.sceneChanged(to: .inactive, in: data)
            #expect(!exists)
            await AppRoot.sceneChanged(to: .active, in: data)
            #expect(exists)
        }
    }

    /// A file lies where the folder should be. Nothing is thrown, and the file stays.
    @Test func aStoreThatCannotBeOpenedIsLeftAlone() async throws {
        try await withData { data in
            try Data("x".utf8).write(to: folder)
            await AppRoot.sceneChanged(to: .active, in: data)
            #expect(try Data(contentsOf: folder) == Data("x".utf8))
        }
    }

    /// The silent session that an action makes: the sound fails, and the action doesn't.
    @Test func anActionRecordsASessionWithoutSound() async throws {
        try await withData { data in
            let access = TrackerAccess(uptime: AppRoot.uptime) { try await data.tracker() }
            try await StartGoogleDocsSession().run(with: access)
            #expect(try await running(in: data)?.app == .googleDocs)
            #expect(try await !data.coordinator().studySound.isPlaying)
            try await StopGoogleDocsSession().run(with: access)
            #expect(try await running(in: data) == nil)
        }
    }

    private func running(in data: AppData) async throws -> StudySession? {
        try await data.tracker().overview(
            from: .now.addingTimeInterval(-60), to: .now.addingTimeInterval(60)
        ).running
    }
}

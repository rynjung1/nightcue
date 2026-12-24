import Foundation
import NightcueNight
import Testing

// Task 12c. The simulator has no file protection, so only an iPhone can show this. The file lies in a folder of its own
// that is removed at the end, never in the app's real one.

#if targetEnvironment(simulator)
private let onIPhone = false
#else
private let onIPhone = true
#endif

@Suite struct SleepFileOnPhoneTests {
    @Test(.enabled(if: onIPhone, "needs a real iPhone"))
    func theSleepFileIsProtectedAndLeftOutOfBackups() async throws {
        let folder = URL.applicationSupportDirectory.appending(path: "acceptance-\(UUID())")
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "sleep.json")
        let evening = Date(timeIntervalSince1970: 1_700_000_000)
        // The second save replaces the file.
        for _ in 0..<2 {
            try await SleepMemory(file: file).save(SleepStart(night: evening, start: evening))
            let protection = try FileManager.default.attributesOfItem(atPath: file.path)[
                .protectionKey]
            #expect(protection as? FileProtectionType == .completeUntilFirstUserAuthentication)
            var fresh = URL(fileURLWithPath: folder.path, isDirectory: true)
            fresh.removeAllCachedResourceValues()
            let values = try fresh.resourceValues(forKeys: [.isExcludedFromBackupKey])
            #expect(values.isExcludedFromBackup == true)
        }
    }
}

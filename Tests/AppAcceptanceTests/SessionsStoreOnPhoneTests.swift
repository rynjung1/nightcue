import Foundation
import NightcueCore
import NightcueSessions
import Testing

// ws1. The simulator has no file protection, so only an iPhone can show this. The store lies in a folder of its own that
// is removed at the end, never in the app's real one.

#if targetEnvironment(simulator)
private let onIPhone = false
#else
private let onIPhone = true
#endif

@Suite struct SessionsStoreOnPhoneTests {
    private func check(_ folder: URL) throws {
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        // The main file and its side files, else this proves too little.
        #expect(files.count >= 3, "\(files)")
        for file in files {
            let path = folder.appending(path: file).path
            let protection = try FileManager.default.attributesOfItem(atPath: path)[.protectionKey]
            #expect(
                protection as? FileProtectionType == .completeUntilFirstUserAuthentication,
                "\(file)")
        }
        var fresh = URL(fileURLWithPath: folder.path, isDirectory: true)
        fresh.removeAllCachedResourceValues()
        let values = try fresh.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }

    @Test(.enabled(if: onIPhone, "needs a real iPhone"))
    func everyFileOfTheStoreIsProtectedAndLeftOutOfBackups() async throws {
        let folder = URL.applicationSupportDirectory.appending(path: "acceptance-\(UUID())")
        defer { try? FileManager.default.removeItem(at: folder) }
        for _ in 0..<2 {
            let stores = try await NightcueStores(folder: folder)
            _ = try await stores.sessions.begin(app: .paper, mode: .alone, at: .now)
            try check(folder)
            // This makes the side files anew.
            try await stores.sessions.deleteAll()
            _ = try await stores.sessions.begin(app: .paper, mode: .alone, at: .now)
            try check(folder)
        }
    }
}

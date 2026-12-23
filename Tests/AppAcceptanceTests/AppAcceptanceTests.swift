import Foundation
import SwiftData
import Testing

// Task 6: these run inside the app on the simulator, so they see what the system really gives it.

@Test func testsRunInsideTheApp() {
    #expect(Bundle.main.bundleIdentifier == "com.rynjung.nightcue")
}

@Test func theAppCanWriteToTheSharedContainer() throws {
    let container = try #require(
        FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.com.rynjung.nightcue"),
        "the App Group entitlement is missing")
    let file = container.appending(path: "acceptance-\(UUID()).txt")
    defer { try? FileManager.default.removeItem(at: file) }
    try Data("shared".utf8).write(to: file)
    #expect(try Data(contentsOf: file) == Data("shared".utf8))
}

// Task 17. The simulator has no file protection, so only an iPhone can show this. The class expected below is the
// default: writable while the phone is locked, once it has been unlocked after a restart. ws1 tests its own store.

#if targetEnvironment(simulator)
private let onIPhone = false
#else
private let onIPhone = true
#endif

@Model final class ProtectionProbe {
    var text: String
    init(text: String) { self.text = text }
}

@Test(.enabled(if: onIPhone, "needs a real iPhone"))
func aSharedStoreCanBeWrittenWhileThePhoneIsLocked() throws {
    let container = try #require(
        FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.com.rynjung.nightcue"))
    let folder = container.appending(path: "acceptance-\(UUID())")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }

    let configuration = ModelConfiguration(
        url: folder.appending(path: "probe.store"), cloudKitDatabase: .none)
    let store = try ModelContainer(for: ProtectionProbe.self, configurations: configuration)
    let context = ModelContext(store)
    context.insert(ProtectionProbe(text: "probe"))
    try context.save()

    let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    #expect(files.contains("probe.store"))
    for file in files {
        let path = folder.appending(path: file).path
        let protection = try FileManager.default.attributesOfItem(atPath: path)[.protectionKey]
        #expect(
            protection as? FileProtectionType == .completeUntilFirstUserAuthentication, "\(file)")
    }
}

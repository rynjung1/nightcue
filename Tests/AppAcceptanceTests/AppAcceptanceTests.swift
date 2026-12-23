import Foundation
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

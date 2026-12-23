import Foundation
import Testing

@testable import S2NightAudio

/// What the screen says about the files on disk.
@MainActor
struct SavedTests {
    private let night = Night()
    private var controller: NightController { night.controller }

    /// Looks at the disk until the screen says this, for up to 5 s.
    private func expect(_ text: String, isWarning: Bool = false, by controller: NightController)
        async throws
    {
        let line = NightController.SavedLine(text: text, isWarning: isWarning)
        for _ in 0..<500 where controller.saved != line {
            controller.lookAtDisk()
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(controller.saved == line)
    }

    private func expect(_ text: String, isWarning: Bool = false) async throws {
        try await expect(text, isWarning: isWarning, by: controller)
    }

    private func rowsOnDisk(_ file: NightFile?) -> Int {
        night.text(file).split(separator: "\n").count
    }

    /// Makes sure that the levels so far are on disk: an event writes everything before it.
    private func addEvent() {
        controller.file?.add("test", at: night.clock.now)
    }

    @Test func rowsGrowAndTheirAgeIsShown() async throws {
        await night.begin()
        let first = rowsOnDisk(controller.file)
        #expect(first > 0)
        try await expect("Saved: \(first) rows, last one 0 s ago")

        night.run(seconds: 5)
        addEvent()
        let second = rowsOnDisk(controller.file)
        #expect(second >= first + 5)
        try await expect("Saved: \(second) rows, last one 0 s ago")
        night.clock.advance(4)
        controller.tick()
        #expect(controller.saved.text.hasSuffix("last one 4 s ago"))
        #expect(!controller.saved.isWarning)
    }

    /// The rows go on in memory, but not on disk.
    @Test func aFileThatStopsGrowingIsRed() async throws {
        await night.start()
        addEvent()
        let file = try #require(controller.file)
        let count = rowsOnDisk(file)
        try await expect("Saved: \(count) rows, last one 0 s ago")
        let release = DispatchSemaphore(value: 0)
        file.queue.async { release.wait() }
        night.run(seconds: 14)
        try await expect("Saved: \(count) rows, last one 14 s ago")
        night.run(seconds: 1)
        try await expect("Saved: \(count) rows, last one 15 s ago", isWarning: true)
        release.signal()
        addEvent()
        try await expect("Saved: \(rowsOnDisk(file)) rows, last one 0 s ago")
    }

    /// The clock on the wall goes back an hour, and nothing more is written.
    @Test func aClockThatIsSetBackHidesNothing() async throws {
        await night.start()
        addEvent()
        let count = rowsOnDisk(controller.file)
        try await expect("Saved: \(count) rows, last one 0 s ago")
        night.clock.moveWallClock(-3600)
        night.clock.advance(15)
        try await tickUntilRed()
        #expect(controller.saved.text.hasSuffix("last one 15 s ago"))
    }

    private func tickUntilRed() async throws {
        // Holds back what the tick itself writes.
        let release = DispatchSemaphore(value: 0)
        controller.file?.queue.async { release.wait() }
        controller.tick()
        #expect(controller.saved.isWarning)
        release.signal()
    }

    /// Nothing on disk at all, while the night runs.
    @Test func noFileIsRedToo() async throws {
        try FileManager.default.createDirectory(
            at: night.folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        // In the place of the folder.
        try Data().write(to: night.folder)
        #expect(NightReader(folder: night.folder).nights() == nil)
        try await expect("Nights saved on this iPhone: unknown")
        await night.begin()
        try await expect("Saved: 0 rows")
        night.run(seconds: 14)
        try await expect("Saved: 0 rows")
        night.run(seconds: 1)
        try await expect("Saved: 0 rows", isWarning: true)
    }

    @Test func endedNightsAreCounted() async throws {
        #expect(!night.filesExist)
        try await expect("Nights saved on this iPhone: 0")
        for count in 1...3 {
            await night.start()
            #expect(controller.saved.text.hasPrefix("Saved: "))
            controller.end()
            #expect(controller.saved.text.hasPrefix("Nights saved"))
            try await expect("Nights saved on this iPhone: \(count)")
        }
        // Neither of them is a night.
        try Data().write(to: night.folder.appending(path: "night-empty.csv"))
        try Data("x".utf8).write(to: night.folder.appending(path: "other.txt"))
        #expect(NightReader(folder: night.folder).nights() == 3)
        // Another launch counts the same.
        let next = NightController(hardware: night.hardware, folder: night.folder)
        try await expect("Nights saved on this iPhone: 3", by: next)
    }

    /// Where the app itself saves its nights. Removes only its own file.
    @Test func theRealFolderHoldsTheNight() async throws {
        let folder = S2NightAudioApp.folder
        let home = URL(filePath: NSHomeDirectory()).resolvingSymlinksInPath()
        #expect(folder.resolvingSymlinksInPath().path.hasPrefix(home.path + "/"))
        let before = try #require(NightReader(folder: folder).nights())
        let clock = night.clock
        let controller = NightController(
            hardware: night.hardware, folder: folder, now: { clock.now },
            calendar: { Night.calendar }, uptime: { clock.uptime })
        try await expect("Nights saved on this iPhone: \(before)", by: controller)
        await controller.startCheck()
        controller.heard()
        await controller.start(noiseLevel: -40)
        let file = try #require(controller.file)
        defer { try? FileManager.default.removeItem(at: file.url) }
        #expect(file.url.deletingLastPathComponent().path == folder.path)
        let count = rowsOnDisk(file)
        #expect(count > 0)
        try await expect("Saved: \(count) rows, last one 0 s ago", by: controller)
        // The screen follows the file, not what the app wrote itself.
        let handle = try FileHandle(forWritingTo: file.url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("E,\(clock.now.timeIntervalSince1970),by hand\n".utf8))
        try handle.close()
        try await expect("Saved: \(count + 1) rows, last one 0 s ago", by: controller)
        controller.end()
        try await expect("Nights saved on this iPhone: \(before + 1)", by: controller)
        file.queue.sync {}
    }

    /// Only whole rows count, and a file that got shorter is counted anew.
    @Test func readingGoesOnWhereItStopped() throws {
        try FileManager.default.createDirectory(at: night.folder, withIntermediateDirectories: true)
        let url = night.folder.appending(path: "night-1.csv")
        let reader = NightReader(folder: night.folder)
        #expect(reader.rows(in: url) == SavedRows())
        func write(_ text: String, _ count: Int, _ last: Double) throws {
            try Data(text.utf8).write(to: url)
            let rows = SavedRows(count: count, last: Date(timeIntervalSince1970: last))
            #expect(reader.rows(in: url) == rows)
            #expect(reader.rows(in: url) == rows, "nothing new")
        }
        try write("L,10.1,-50.0\nL,10.2,-5", 1, 10.1)
        try write("L,10.1,-50.0\nL,10.2,-50.0\nE,11.5,route a,b\n", 3, 11.5)
        try write("L,10.1,-50.0\nL,10.2,-50.0\n", 2, 10.2)
        try FileManager.default.removeItem(at: url)
        #expect(reader.rows(in: url) == SavedRows())
    }

    /// A night has several megabytes, so what was counted is not read again.
    @Test func onlyNewRowsAreRead() throws {
        try FileManager.default.createDirectory(at: night.folder, withIntermediateDirectories: true)
        let url = night.folder.appending(path: "night-1.csv")
        let reader = NightReader(folder: night.folder)
        try Data("L,10.1,-50.0\nL,10.2,-50.0\n".utf8).write(to: url)
        #expect(reader.rows(in: url).count == 2)
        // The same length with more line ends, and one new row.
        try Data("\n\n\n\n\n\n\n\n\n\n\n\n\nL,10.2,-50.0\nL,10.3,-50.0\n".utf8).write(to: url)
        let rows = SavedRows(count: 3, last: Date(timeIntervalSince1970: 10.3))
        #expect(reader.rows(in: url) == rows)
    }

    /// A check alone is not a night, and the screen says so until one runs.
    @Test func afterACheckTheScreenSaysThatNoNightRuns() async throws {
        #expect(controller.nextStep == nil)
        await controller.startCheck()
        #expect(controller.nextStep == nil)
        controller.heard()
        let step = try #require(controller.nextStep)
        #expect(step.contains("No night runs yet"))
        #expect(step.contains("\"Start the night\""))
        #expect(NightController.startTitle == "Start the night")
        #expect(!controller.isRunning && !night.filesExist)
        // A refused start says itself what to do.
        night.hardware.outputVolume = 0.6
        await controller.start(noiseLevel: -40)
        #expect(!controller.isRunning && controller.checkResult != nil)
        #expect(controller.message?.contains("Do a new hearing check first") == true)
        #expect(controller.nextStep == nil)
        await night.check()
        #expect(controller.nextStep == step)
        await controller.start(noiseLevel: -40)
        #expect(controller.isRunning && controller.nextStep == nil)
        controller.end()
        #expect(controller.nextStep == nil)
        await controller.startCheck()
        controller.cancelCheck()
        #expect(controller.nextStep == nil)
    }
}

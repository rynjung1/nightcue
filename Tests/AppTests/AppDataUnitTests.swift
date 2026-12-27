import Foundation
import NightcueCore
import NightcueNight
import NightcueSessions
import NightcueTestSupport
import SQLite3
import Synchronization
import Testing

@testable import Nightcue

// What the acceptance tests of AppData don't reach: a deletion while something hangs or fails. The store is the real
// one.

private let ceiling = DBFS(value: -40)
private let sigA = SignatureID(rawValue: "sig-01")
/// 20:00 where the tests run, as the study day follows the phone's time zone.
private let evening =
    Calendar.current.date(from: DateComponents(year: 2025, month: 6, day: 10, hour: 20)) ?? .now

/// Stops calls halfway until the test lets them go on.
private actor Gate {
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var isOpen = false
    private(set) var count = 0
    func pass() async {
        count += 1
        if !isOpen { await withCheckedContinuation { waiting.append($0) } }
    }
    func open() {
        isOpen = true
        for waiter in waiting { waiter.resume() }
        waiting = []
    }
}

/// A player that is slow to start a loop, and plays it all the same once it has begun.
private struct SlowPlayer: StudySoundPlayer {
    let base: FakeStudySoundPlayer
    let gate: Gate
    var isPlaying: Bool { get async { await base.isPlaying } }
    func start(signature: SignatureID, mode: ListeningMode) async throws {
        await gate.pass()
        try await base.start(signature: signature, mode: mode)
    }
    func stop() async { await base.stop() }
}

/// A second connection to the store's file, as only a test may have it.
private final class Connection {
    private var database: OpaquePointer?

    init(_ file: URL) throws {
        try #require(
            sqlite3_open_v2(file.path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
        sqlite3_busy_timeout(database, 1_000)
    }
    deinit { sqlite3_close(database) }

    func run(_ statement: String) throws {
        let code = sqlite3_exec(database, statement, nil, nil, nil)
        try #require(code == SQLITE_OK, "\(statement): \(code)")
    }
}

private final class Bench {
    let folder = FileManager.default.temporaryDirectory.appending(path: "nightcue-app-\(UUID())")
    let clock = FakeClock(now: evening)
    let engine = FakeNightAudioEngine()
    let player = FakeStudySoundPlayer()
    let parts: NightParts
    let data: AppData

    init(playerGate: Gate? = nil) {
        var sound: any StudySoundPlayer = player
        if let playerGate { sound = SlowPlayer(base: player, gate: playerGate) }
        let begin = ContinuousClock.now
        let clock = clock
        parts = NightParts(
            engine: engine,
            hearingCheck: FakeHearingCheck(levelWhenHeard: ceiling, engine: engine),
            studySound: sound, microphoneIsAllowed: { true },
            planner: FakeNightPlanner(
                plan: NightPlan(
                    night: evening, cued: [], uncuedControl: nil, isAdaptationNight: false,
                    controlSignature: sigA, cueWindow: 900...10_800, cueInterval: 10,
                    maxCueTime: 1_800, ceiling: ceiling)),
            maxCueTime: { 1_800 },
            sleepSignal: FakeSleepSignalSource {
                SleepEstimate(
                    time: $0.time, sleepOnset: nil, pDeep: 0, stirring: false, signalOK: true)
            },
            makeController: { _ in FakeCueController(script: []) }, clock: clock,
            uptime: { begin + .seconds(clock.now.timeIntervalSince(evening)) })
        data = AppData(folder: folder, parts: parts)
    }
    deinit { try? FileManager.default.removeItem(at: folder) }

    var store: URL { folder.appending(path: "store") }
    var database: URL { store.appending(path: "nightcue.store") }
    var mark: URL { folder.appending(path: "deletion-due") }

    func saveASubject() async throws -> Subject {
        let subject = Subject(
            id: UUID(), name: "Marzipanology", signatureID: sigA, studyApps: [.googleDocs],
            schedule: [])
        try await data.subjects().save(subject)
        return subject
    }

    func startNight() async throws {
        let coordinator = try await data.coordinator()
        try await coordinator.prepare()
        try await coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
        _ = try await coordinator.hearingCheck.heard()
        try await coordinator.startNight(noiseLevel: DBFS(value: -50))
    }

    /// Waits until the night's record is in the store.
    func waitUntilSaved() async throws {
        let coordinator = try await data.coordinator()
        while await !coordinator.unsavedNights.isEmpty {
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    func expectEmpty() async throws {
        #expect(try await data.subjects().all().isEmpty)
        #expect(try await data.selfChecks().scores(from: .distantPast, to: .distantFuture).isEmpty)
        #expect(try await data.coordinator().nights(last: 9).isEmpty)
        let overview = try await data.tracker().overview(from: .distantPast, to: .distantFuture)
        #expect(overview.usable.isEmpty && overview.needsEnd.isEmpty && overview.running == nil)
        #expect(!FileManager.default.fileExists(atPath: mark.path))
    }
}

@Suite(.serialized) struct AppDataUnitTests {
    /// The player waits for headphones, for example, while everything is deleted.
    @Test(.timeLimit(.minutes(1))) func aLoopThatIsStartingIsEndedToo() async throws {
        let gate = Gate()
        let bench = Bench(playerGate: gate)
        let subject = try await bench.saveASubject()
        let session = try await bench.data.tracker().start(app: .googleDocs, mode: .alone)
        let data = bench.data
        let starting = Task {
            try await data.tracker().confirm(subject: subject.id, for: session.id)
        }
        while await gate.count == 0 { await Task.yield() }
        let deleting = Task { try await data.deleteEverything() }
        try await Task.sleep(for: .milliseconds(300))
        #expect(FileManager.default.fileExists(atPath: bench.database.path), "it waits")
        #expect(
            FileManager.default.fileExists(atPath: bench.mark.path), "in case the app is killed")
        await gate.open()
        // Whether the answer was still saved doesn't matter.
        _ = await starting.result
        try await deleting.value
        #expect(bench.player.playing == nil)
        try await bench.expectEmpty()
        #expect(bench.player.playing == nil)
    }

    /// The store is slow with the end of a night, and everything is deleted before it has answered.
    @Test(.timeLimit(.minutes(1))) func anEndThatWaitsForItsSaveIsDeletedToo() async throws {
        let bench = Bench()
        try await bench.startNight()
        try await bench.waitUntilSaved()
        var other: Connection? = try Connection(bench.database)
        try other?.run("BEGIN IMMEDIATE")
        let data = bench.data
        let ending = Task { try await data.coordinator().endNight() }
        while bench.engine.isNoisePlaying { await Task.yield() }
        try await Task.sleep(for: .milliseconds(100))
        let deleting = Task { try await data.deleteEverything() }
        try await Task.sleep(for: .milliseconds(300))
        #expect(FileManager.default.fileExists(atPath: bench.database.path), "it waits")
        #expect(
            FileManager.default.fileExists(atPath: bench.mark.path), "in case the app is killed")
        try other?.run("ROLLBACK")
        // The deletion also waits for every connection to the file.
        other = nil
        try await ending.value
        try await deleting.value
        try await bench.expectEmpty()
        try await Task.sleep(for: .milliseconds(200))
        try await bench.expectEmpty()
    }

    /// Nothing can be saved, and what the coordinator keeps for later must not come back after the deletion.
    @Test(.timeLimit(.minutes(1))) func whatCouldNotBeSavedDoesNotComeBack() async throws {
        let bench = Bench()
        _ = try await bench.data.subjects()
        do {
            let other = try Connection(bench.database)
            for event in ["INSERT", "UPDATE"] {
                try other.run(
                    "CREATE TRIGGER stop\(event) BEFORE \(event) ON ZNIGHTRECORD "
                        + "BEGIN SELECT abs(-9223372036854775808); END")
            }
        }
        try await bench.startNight()
        try await bench.data.coordinator().endNight()
        #expect(try await bench.data.coordinator().unsavedNights.count == 1)
        #expect(try await bench.data.coordinator().nights(last: 9).count == 1)
        try await bench.data.deleteEverything()
        try await bench.expectEmpty()
        // Saving works again.
        let subject = try await bench.saveASubject()
        try await Task.sleep(for: .milliseconds(200))
        #expect(try await bench.data.coordinator().nights(last: 9).isEmpty)
        #expect(try await bench.data.subjects().all() == [subject])
        try await bench.startNight()
        try await bench.data.coordinator().endNight()
        #expect(try await bench.data.coordinator().unsavedNights.isEmpty)
        #expect(try await bench.data.coordinator().nights(last: 9).count == 1)
    }

    /// The tracker's own checks hold it only while they run. On the store's own types, as a check takes 15 seconds in
    /// the app.
    @Test(.timeLimit(.minutes(1))) func aTrackerThatHasWatchedLetsGo() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "nightcue-app-\(UUID())")
        defer { try? FileManager.default.removeItem(at: folder) }
        let sleeps = Mutex(0)
        do {
            let stores = try await NightcueStores(folder: folder)
            let tracker = SessionTracker(
                subjects: stores.subjects, sessions: stores.sessions,
                player: FakeStudySoundPlayer(), clock: FakeClock(now: evening),
                sleep: { _ in
                    sleeps.withLock { $0 += 1 }
                    try await Task.sleep(for: .milliseconds(5))
                })
            try await tracker.start(app: .googleDocs, mode: .alone)
            // The third sleep begins after two checks.
            while sleeps.withLock({ $0 }) < 3 { await Task.yield() }
        }
        try await NightcueStores.erase(folder: folder)
        #expect(try await NightcueStores(folder: folder).subjects.all().isEmpty)
    }

    /// The caller's screen may be gone before the deletion is done.
    @Test(.timeLimit(.minutes(1))) func aCancelledCallerDoesNotStopTheDeletion() async throws {
        let bench = Bench()
        _ = try await bench.saveASubject()
        let data = bench.data
        // Without someone to wait for, there is nothing that a cancellation could cut short.
        var held: SessionTracker? = try await data.tracker()
        let deleting = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await data.deleteEverything()
        }
        try await Task.sleep(for: .milliseconds(200))
        withExtendedLifetime(held) {}
        held = nil
        try await deleting.value
        #expect(!FileManager.default.fileExists(atPath: bench.database.path))
        try await bench.expectEmpty()
    }

    /// Who asks while a deletion goes on gets new objects, and two deletions at once are fine.
    @Test(.timeLimit(.minutes(1))) func callsDuringADeletionGetNewObjects() async throws {
        let bench = Bench()
        _ = try await bench.saveASubject()
        weak let old = try await bench.data.tracker()
        #expect(old != nil)
        let data = bench.data
        async let first: Void = data.deleteEverything()
        async let second: Void = data.deleteEverything()
        async let subjects = data.subjects().all()
        try await first
        try await second
        _ = try await subjects
        #expect(old == nil)
        try await bench.expectEmpty()
    }

    /// Something in the mark's place keeps it from being written.
    @Test(.timeLimit(.minutes(1))) func withoutItsMarkTheDeletionGoesOn() async throws {
        let bench = Bench()
        _ = try await bench.saveASubject()
        try FileManager.default.createDirectory(
            at: bench.mark.appending(path: "more"), withIntermediateDirectories: true)
        try await bench.data.deleteEverything()
        #expect(!FileManager.default.fileExists(atPath: bench.database.path))
        try await bench.expectEmpty()
    }

    /// With the mark the sleep goes after the store: while someone holds that, nothing is gone yet.
    @Test(.timeLimit(.minutes(1))) func withItsMarkTheSleepGoesLast() async throws {
        let bench = Bench()
        try await bench.startNight()
        try await bench.data.coordinator().endNight()
        let sleep = bench.folder.appending(path: "sleep/sleep.json")
        do {
            let held = try await bench.data.tracker()
            await #expect(throws: NightcueStoresError.self) {
                try await bench.data.deleteEverything()
            }
            #expect(FileManager.default.fileExists(atPath: bench.mark.path))
            #expect(FileManager.default.fileExists(atPath: sleep.path))
            withExtendedLifetime(held) {}
        }
        try await bench.data.deleteEverything()
        #expect(!FileManager.default.fileExists(atPath: sleep.path))
        try await bench.expectEmpty()
    }

    /// No mark, and the sleep can't be removed first. The store goes all the same, and the sleep with the next try.
    @Test(.timeLimit(.minutes(1))) func aSleepThatStaysHoldsUpNoDeletion() async throws {
        let bench = Bench()
        _ = try await bench.saveASubject()
        try await bench.startNight()
        try await bench.data.coordinator().endNight()
        let sleep = bench.folder.appending(path: "sleep")
        let file = sleep.appending(path: "sleep.json")
        func setRights(_ rights: Int) throws {
            for folder in [bench.folder, sleep]
            where FileManager.default.fileExists(atPath: folder.path) {
                try FileManager.default.setAttributes(
                    [.posixPermissions: rights], ofItemAtPath: folder.path)
            }
        }
        try setRights(0o500)
        defer { try? setRights(0o700) }
        await #expect(throws: (any Error).self) { try await bench.data.deleteEverything() }
        #expect(!FileManager.default.fileExists(atPath: bench.mark.path))
        #expect(!FileManager.default.fileExists(atPath: bench.database.path))
        #expect(FileManager.default.fileExists(atPath: file.path))
        try setRights(0o700)
        try await bench.expectEmpty()
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    /// Neither the mark can be written nor the folder of the sleep removed. While this app runs it knows that all the
    /// same.
    @Test(.timeLimit(.minutes(1))) func aFailedDeletionWithoutAMarkIsRemembered() async throws {
        let bench = Bench()
        _ = try await bench.saveASubject()
        try await bench.startNight()
        try await bench.data.coordinator().endNight()
        func setRights(_ rights: Int) throws {
            try FileManager.default.setAttributes(
                [.posixPermissions: rights], ofItemAtPath: bench.folder.path)
        }
        try setRights(0o500)
        defer { try? setRights(0o700) }
        await #expect(throws: (any Error).self) { try await bench.data.deleteEverything() }
        #expect(!FileManager.default.fileExists(atPath: bench.mark.path))
        await #expect(throws: (any Error).self) { try await bench.data.subjects() }
        try setRights(0o700)
        try await bench.expectEmpty()
        #expect(
            !FileManager.default.fileExists(atPath: bench.folder.appending(path: "sleep").path))
    }

    /// Making it opens and writes nothing, and with nothing there a deletion has nothing to do.
    @Test(.timeLimit(.minutes(1))) func nothingIsDoneBeforeItIsAsked() async throws {
        let bench = Bench()
        #expect(!FileManager.default.fileExists(atPath: bench.folder.path))
        try await bench.data.deleteEverything()
        try await bench.expectEmpty()
    }

    /// A session from before Start Night may already be in the plan, so it isn't continued.
    @Test(.timeLimit(.minutes(1))) func startNightSettlesTheTracker() async throws {
        let bench = Bench()
        let tracker = try await bench.data.tracker()
        let first = try await tracker.start(app: .googleDocs, mode: .alone)
        try await bench.data.coordinator().prepare()
        try await bench.data.coordinator().leave()
        let second = try await tracker.start(app: .googleDocs, mode: .alone)
        #expect(first.id != second.id)
    }

    /// The level of a hearing check counts for 30 minutes, by the clock that the app gives.
    @Test(.timeLimit(.minutes(1))) func theCoordinatorGetsTheUptime() async throws {
        let bench = Bench()
        let coordinator = try await bench.data.coordinator()
        try await coordinator.prepare()
        try await coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
        _ = try await coordinator.hearingCheck.heard()
        bench.clock.advance(by: 31 * 60)
        await #expect(throws: NightAudioError.hearingCheckNeeded) {
            try await coordinator.startNight(noiseLevel: DBFS(value: -50))
        }
    }

    /// A tracker that is gone must not look like a day without study.
    @Test(.timeLimit(.minutes(1))) func aCoordinatorWithoutItsTrackerRefusesTheNight() async throws
    {
        let bench = Bench()
        var last: AppData? = AppData(folder: bench.folder, parts: bench.parts)
        let coordinator = try #require(try await last?.coordinator())
        try await coordinator.prepare()
        await coordinator.leave()
        last = nil
        await #expect(throws: NightCoordinatorError.studyDataUnreadable) {
            try await coordinator.prepare()
        }
    }

    // MARK: One entry that can't be read

    /// Makes the content of every session, or every night, unreadable.
    private func damage(_ table: String, in bench: Bench) throws {
        try Connection(bench.database).run("UPDATE \(table) SET ZCONTENT = x'07'")
    }

    /// Its loop plays on until it is stopped, and then nothing of it is left.
    @Test(.timeLimit(.minutes(1))) func aDamagedSessionThatRunsCanGo() async throws {
        let bench = Bench()
        let subject = try await bench.saveASubject()
        let tracker = try await bench.data.tracker()
        let session = try await tracker.start(app: .googleDocs, mode: .alone)
        try await tracker.confirm(subject: subject.id, for: session.id)
        try damage("ZSESSIONRECORD", in: bench)
        let entries = try await bench.data.entriesThatBlockTheNight()
        #expect(entries.map(\.kind) == [.session])
        try await bench.data.delete(try #require(entries.first))
        #expect(bench.player.playing != nil)
        // The store doesn't know it any more. Whether that is an error doesn't matter here, only that it is over.
        try? await tracker.stop(app: .googleDocs)
        #expect(bench.player.playing == nil)
        #expect(try await bench.data.entriesThatBlockTheNight().isEmpty)
        try await bench.startNight()
        try await bench.data.coordinator().endNight()
        let next = try await tracker.start(app: .googleDocs, mode: .alone)
        #expect(next.id != session.id)
    }

    /// Start Night opens with the damaged session still running.
    @Test(.timeLimit(.minutes(1))) func startNightWorksAfterItsDamagedSessionIsGone() async throws {
        let bench = Bench()
        _ = try await bench.data.tracker().start(app: .googleDocs, mode: .alone)
        try damage("ZSESSIONRECORD", in: bench)
        await #expect(throws: NightCoordinatorError.studyDataUnreadable) {
            try await bench.data.coordinator().prepare()
        }
        for entry in try await bench.data.entriesThatBlockTheNight() {
            try await bench.data.delete(entry)
        }
        try await bench.startNight()
        #expect(try await bench.data.coordinator().plan?.maxCueTime == 1_800)
        try await bench.data.coordinator().endNight()
    }

    /// Without a date nobody knows its day, so it makes every reading fail, also weeks later.
    @Test(.timeLimit(.minutes(1))) func aSessionWithoutADateIsNamedToo() async throws {
        let bench = Bench()
        _ = try await bench.data.tracker().start(app: .googleDocs, mode: .alone)
        try await bench.data.tracker().stop(app: .googleDocs)
        try Connection(bench.database).run(
            "UPDATE ZSESSIONRECORD SET ZCONTENT = x'07', ZSTART = x'07'")
        bench.clock.advance(by: 30 * 24 * 3_600)
        await #expect(throws: NightCoordinatorError.studyDataUnreadable) {
            try await bench.data.coordinator().prepare()
        }
        let entries = try await bench.data.entriesThatBlockTheNight()
        #expect(entries.count == 1 && entries.first?.date == nil)
        try await bench.data.delete(try #require(entries.first))
        try await bench.startNight()
        try await bench.data.coordinator().endNight()
    }

    /// A screen still shows the entry after everything was deleted. It holds up nothing, and a late tap leaves nothing
    /// of it in the new data.
    @Test(.timeLimit(.minutes(1))) func anEntryFromBeforeTheDeletionDoesNothing() async throws {
        let bench = Bench()
        try await bench.startNight()
        try await bench.data.coordinator().endNight()
        try damage("ZNIGHTRECORD", in: bench)
        let entry = try #require(try await bench.data.entriesThatBlockTheNight().first)
        try await bench.data.deleteEverything()
        try await bench.expectEmpty()
        try await bench.data.delete(entry)
        #expect(
            !FileManager.default.fileExists(atPath: bench.folder.appending(path: "sleep").path))
        try await bench.startNight()
        #expect(try await bench.data.coordinator().plan?.maxCueTime == 1_800)
        // During a night it is refused all the same.
        await #expect(throws: NightAudioError.alreadyRunning) { try await bench.data.delete(entry) }
        try await bench.data.coordinator().endNight()
    }

    /// Something else holds the store's file, so the deletion of the entry has to wait.
    @Test(.timeLimit(.minutes(1))) func everythingCanGoWhileOneEntryIsBeingDeleted() async throws {
        let bench = Bench()
        try await bench.startNight()
        try await bench.data.coordinator().endNight()
        try damage("ZNIGHTRECORD", in: bench)
        let entry = try #require(try await bench.data.entriesThatBlockTheNight().first)
        var other: Connection? = try Connection(bench.database)
        try other?.run("BEGIN IMMEDIATE")
        let data = bench.data
        let one = Task { try await data.delete(entry) }
        try await Task.sleep(for: .milliseconds(300))
        let everything = Task { try await data.deleteEverything() }
        try await Task.sleep(for: .milliseconds(300))
        try other?.run("ROLLBACK")
        other = nil
        _ = await one.result
        try await everything.value
        try await bench.expectEmpty()
    }

    /// Only the file of the sleep is damaged, and tonight's record was deleted before.
    @Test(.timeLimit(.minutes(1))) func aDamagedSleepFileDoesNotBringTheCuesBack() async throws {
        let bench = Bench()
        try await bench.startNight()
        try await bench.data.coordinator().endNight()
        try damage("ZNIGHTRECORD", in: bench)
        let entry = try #require(try await bench.data.entriesThatBlockTheNight().first)
        try await bench.data.delete(entry)
        try Data("{".utf8).write(to: bench.folder.appending(path: "sleep/sleep.json"))
        let next = AppData(folder: bench.folder, parts: bench.parts)
        let coordinator = try await next.coordinator()
        try await coordinator.prepare()
        try await coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
        _ = try await coordinator.hearingCheck.heard()
        try await coordinator.startNight(noiseLevel: DBFS(value: -50))
        #expect(await coordinator.plan?.maxCueTime == 0)
        await coordinator.endNight()
    }
}

import Foundation
import NightcueCore
import NightcueNight
import NightcueSessions
import NightcueTestSupport
import SQLite3
import SwiftUI
import Synchronization
import Testing

@testable import Nightcue

// Task 12b. The real store and session tracker with the night coordinator. Sound and sensing are fakes.

private let ceiling = DBFS(value: -40)
private let sigA = SignatureID(rawValue: "sig-01")
private let name = "Marzipanology"
private let minute: TimeInterval = 60

private func samplePlan(night: Date, maxCueTime: TimeInterval = 1_800) -> NightPlan {
    NightPlan(
        night: night, cued: [], uncuedControl: nil, isAdaptationNight: false,
        controlSignature: sigA, cueWindow: 900...10_800, cueInterval: 10, maxCueTime: maxCueTime,
        ceiling: ceiling)
}

/// Holds up the engine's end of a cue, as a slow engine would.
private actor Hold {
    private var isOpen = true
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private(set) var count = 0
    func arm() { isOpen = false }
    func wait() async {
        guard !isOpen else { return }
        count += 1
        await withCheckedContinuation { waiting.append($0) }
    }
    func open() {
        isOpen = true
        for one in waiting { one.resume() }
        waiting = []
    }
}

private struct SlowEngine: NightAudioEngine {
    let base: FakeNightAudioEngine
    let hold: Hold
    func beginNight(source: SoundSource, noiseLevel: DBFS, ceiling: DBFS) async throws {
        try await base.beginNight(source: source, noiseLevel: noiseLevel, ceiling: ceiling)
    }
    func play(signature: SignatureID, level: DBFS) async throws {
        try await base.play(signature: signature, level: level)
        await hold.wait()
    }
    func lowerCeiling(byDecibels decibels: Double) async throws -> DBFS {
        try await base.lowerCeiling(byDecibels: decibels)
    }
    func stopCues() async { await base.stopCues() }
    func endNight() async { await base.endNight() }
    func events() -> AsyncStream<AudioEvent> { base.events() }
    func micLevels() -> AsyncStream<MicLevelSample> { base.micLevels() }
}

/// A study player whose starts wait at the hold. They play when they are let go, however late that is.
private struct SlowPlayer: StudySoundPlayer {
    let base: FakeStudySoundPlayer
    let hold: Hold

    var isPlaying: Bool { get async { await base.isPlaying } }
    func start(signature: SignatureID, mode: ListeningMode) async throws {
        await hold.wait()
        try await base.start(signature: signature, mode: mode)
    }
    func stop() async { await base.stop() }
}

/// Waits until no connection has the file open. SQLite closes a moment after the last store is let go, and still writes
/// to the file. As in ws1's tests, which this target can't import.
private func untilClosed(_ file: URL) async throws {
    while true {
        try Task.checkCancellation()
        var connection: OpaquePointer?
        defer { sqlite3_close(connection) }
        try #require(
            sqlite3_open_v2(file.path, &connection, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
        // With this mode the first read needs the file for itself.
        sqlite3_exec(connection, "PRAGMA locking_mode = EXCLUSIVE", nil, nil, nil)
        let read = sqlite3_exec(connection, "SELECT 1 FROM sqlite_master", nil, nil, nil)
        if read == SQLITE_OK { return }
        try #require(read == SQLITE_BUSY)
        try await Task.sleep(for: .milliseconds(5))
    }
}

/// A folder of its own for each test, with the app's data in it. `restart()` is a new start of the app.
private final class Bench {
    let folder = FileManager.default.temporaryDirectory.appending(path: "nightcue-app-\(UUID())")
    let clock: FakeClock
    let engine = FakeNightAudioEngine()
    let player = FakeStudySoundPlayer()
    let planner: FakeNightPlanner
    let hold = Hold()
    let playerHold = Hold()
    private(set) var data: AppData

    init() throws {
        // 20:00 in the time zone of this phone, as the study day follows it.
        let now = try #require(
            Calendar.current.date(from: DateComponents(year: 2025, month: 6, day: 10, hour: 20)))
        clock = FakeClock(now: now)
        planner = FakeNightPlanner(
            plan: samplePlan(night: now))
        data = Self.data(folder, clock, engine, player, planner, hold, playerHold)
    }
    deinit { try? FileManager.default.removeItem(at: folder) }

    private static func data(
        _ folder: URL, _ clock: FakeClock, _ engine: FakeNightAudioEngine,
        _ player: FakeStudySoundPlayer, _ planner: FakeNightPlanner, _ hold: Hold,
        _ playerHold: Hold
    ) -> AppData {
        let begin = clock.now
        return AppData(
            folder: folder,
            parts: NightParts(
                engine: SlowEngine(base: engine, hold: hold),
                hearingCheck: FakeHearingCheck(levelWhenHeard: ceiling, engine: engine),
                studySound: SlowPlayer(base: player, hold: playerHold),
                microphoneIsAllowed: { true }, planner: planner,
                maxCueTime: { 1_800 },
                sleepSignal: FakeSleepSignalSource {
                    SleepEstimate(
                        time: $0.time, sleepOnset: nil, pDeep: 0.9, stirring: false, signalOK: true)
                },
                makeController: { _ in
                    FakeCueController(script: [[.play(sigA, level: ceiling)]])
                }, clock: clock,
                // Jumps with the clock that the test moves, and also goes on by itself: the limits for a player that
                // never answers count on it.
                uptime: { .now + .seconds(clock.now.timeIntervalSince(begin)) }, extraTime: nil
            ))
    }

    func restart() { data = Self.data(folder, clock, engine, player, planner, hold, playerHold) }

    /// A subject with a name to look for, and a loop that plays for it.
    func beginStudying() async throws {
        let subject = Subject(
            id: UUID(), name: name, signatureID: sigA, studyApps: [.googleDocs], schedule: [])
        try await data.subjects().save(subject)
        let tracker = try await data.tracker()
        let session = try await tracker.start(app: .googleDocs, mode: .alone)
        try await tracker.confirm(subject: subject.id, for: session.id)
        #expect(player.playing != nil)
    }

    /// Starts a session as an automation does, for the subject that is there.
    func beginSession() async throws {
        let subject = try #require(try await data.subjects().all().first)
        let tracker = try await data.tracker()
        let session = try await tracker.start(app: .googleDocs, mode: .alone)
        try await tracker.confirm(subject: subject.id, for: session.id)
    }

    /// Lets the time pass as in an app that is awake.
    func pass(minutes: Int) async throws {
        for _ in 0..<(4 * minutes) {
            clock.advance(by: 15)
            try await data.tracker().check()
        }
    }

    func study() async throws {
        try await beginStudying()
        try await pass(minutes: 30)
        try await data.tracker().stop(app: .googleDocs)
    }

    func startNight() async throws {
        let coordinator = try await data.coordinator()
        try await coordinator.prepare()
        try await coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
        _ = try await coordinator.hearingCheck.heard()
        try await coordinator.startNight(noiseLevel: DBFS(value: -50))
    }

    func playOneCue() async throws {
        clock.advance(by: 10)
        engine.send(MicLevelSample(time: clock.now, rms: DBFS(value: -60), cuePlaying: false))
        while engine.played.isEmpty {
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    /// What the planner was given last.
    var planned: (sessions: [StudySession], subjects: [Subject], history: [NightSummary])? {
        guard case .plan(_, let sessions, let subjects, let history, _)? = planner.calls.last
        else { return nil }
        return (sessions, subjects, history)
    }

    var files: [String] {
        (try? FileManager.default.subpathsOfDirectory(atPath: folder.path)) ?? []
    }

    /// The subject's name as it may lie in a file.
    func filesWithTheName() -> [String] {
        files.filter { path in
            let url = folder.appending(path: path)
            guard let bytes = try? Data(contentsOf: url) else { return false }
            return bytes.range(of: Data(name.utf8)) != nil
        }
    }

    /// With 0o500 nothing can be added to the app's folder, or removed from it. What is in its subfolders can.
    func setRights(_ rights: Int) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: rights], ofItemAtPath: folder.path)
    }

    /// Makes the content of every stored session unreadable, and leaves its start as it is.
    func damageTheSessions() throws {
        let file = try #require(files.first { $0.hasSuffix(".store") })
        var connection: OpaquePointer?
        defer { sqlite3_close(connection) }
        let path = folder.appending(path: file).path
        try #require(sqlite3_open_v2(path, &connection, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
        let sql = "UPDATE ZSESSIONRECORD SET ZCONTENT = x'07'"
        // The app may still be writing.
        sqlite3_busy_timeout(connection, 5_000)
        try #require(sqlite3_exec(connection, sql, nil, nil, nil) == SQLITE_OK)
        try #require(sqlite3_changes(connection) == 1)
    }

    /// Runs a statement on the store's file, and returns how many rows it changed or counted.
    @discardableResult func run(_ sql: String) throws -> Int {
        let file = try #require(files.first { $0.hasSuffix(".store") })
        var connection: OpaquePointer?
        defer { sqlite3_close(connection) }
        try #require(
            sqlite3_open_v2(
                folder.appending(path: file).path, &connection, SQLITE_OPEN_READWRITE, nil)
                == SQLITE_OK)
        sqlite3_busy_timeout(connection, 5_000)
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        try #require(sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK)
        let step = sqlite3_step(statement)
        if step == SQLITE_ROW { return Int(sqlite3_column_int64(statement, 0)) }
        try #require(step == SQLITE_DONE)
        return Int(sqlite3_changes(connection))
    }

    /// Nothing is known any more, and nothing is left on the disk.
    func expectNothingLeft() async throws {
        // This opens it, and finishes a deletion that was cut short.
        #expect(try await data.subjects().all().isEmpty)
        #expect(filesWithTheName().isEmpty)
        #expect(!files.contains { $0.hasSuffix("sleep.json") }, "\(files)")
        let overview = try await data.tracker().overview(from: .distantPast, to: .distantFuture)
        #expect(overview.usable.isEmpty && overview.needsEnd.isEmpty && overview.running == nil)
        #expect(try await data.coordinator().nights(last: 9).isEmpty)
    }
}

@Suite(.serialized) struct AppDataTests {
    @Test(.timeLimit(.minutes(1))) func aDayReachesTheNightAndIsKept() async throws {
        let bench = try Bench()
        try await bench.study()
        try await bench.startNight()
        let planned = try #require(bench.planned)
        #expect(planned.subjects.map(\.name) == [name])
        #expect(planned.sessions.count == 1)
        #expect(planned.sessions.first?.end == bench.clock.now)
        try await bench.playOneCue()
        try await bench.data.coordinator().endNight()
        #expect(try await bench.data.coordinator().nights(last: 1).first?.cues.count == 1)

        bench.restart()
        #expect(try await bench.data.coordinator().nights(last: 9).map(\.cues.count) == [1])
        // The sleep goes on: the same record, and the cue counts for it.
        bench.clock.advance(by: 60 * minute)
        try await bench.startNight()
        #expect(bench.planned?.history.count == 1)
        #expect(try await bench.data.coordinator().record?.cues.count == 1)
        _ = try await bench.data.tracker().start(app: .googleDocs, mode: .alone)
        #expect(bench.player.playing == nil, "no study sound during a night")
        try await bench.data.coordinator().endNight()
    }

    /// Two trackers on one store would replace each other's ends.
    @Test(.timeLimit(.minutes(1))) func thereIsOnlyOneOfEach() async throws {
        let bench = try Bench()
        let data = bench.data
        async let one = data.tracker()
        async let two = data.tracker()
        async let three = data.coordinator()
        async let four = data.coordinator()
        #expect(try await one === two)
        #expect(try await three === four)
        #expect(try await data.tracker() === one)
        withExtendedLifetime(bench) {}
    }

    /// A session that runs is ended when Start Night opens. That end is a guess, so Ryan is asked first.
    @Test(.timeLimit(.minutes(1))) func openingStartNightEndsTheSession() async throws {
        let bench = try Bench()
        try await bench.beginStudying()
        try await bench.pass(minutes: 20)
        try await bench.data.coordinator().prepare()
        #expect(bench.player.playing == nil)
        let overview = try await bench.data.tracker().overview(
            from: .distantPast, to: .distantFuture)
        #expect(overview.running == nil && overview.usable.isEmpty)
        #expect(overview.needsEnd.count == 1)
    }

    /// A session of this study day that can't be read refuses the night. The plan must not be made without it.
    @Test(.timeLimit(.minutes(1))) func aDamagedSessionOfTodayRefusesTheNight() async throws {
        let bench = try Bench()
        try await bench.study()
        // Past midnight, in the same study day. The tracker reads what is older than 3 hours less strictly.
        bench.clock.advance(by: 240 * minute)
        try bench.damageTheSessions()
        let coordinator = try await bench.data.coordinator()
        await #expect(throws: NightCoordinatorError.studyDataUnreadable) {
            try await coordinator.prepare()
        }
        #expect(await !coordinator.isNightRunning)
        #expect(!bench.engine.isNoisePlaying && bench.planner.calls.isEmpty)
    }

    /// iOS ended the app during the night, and an automation starts it again. Task 12d.
    @Test(.timeLimit(.minutes(1))) func anAutomationAtNightRecordsInSilence() async throws {
        let bench = try Bench()
        try await bench.study()
        try await bench.startNight()
        let old = try await bench.data.coordinator()
        bench.restart()
        bench.clock.advance(by: 4 * 60 * minute)

        try await bench.beginSession()
        #expect(bench.player.playing == nil, "beside someone who sleeps")
        let overview = try await bench.data.tracker().overview(
            from: .distantPast, to: .distantFuture)
        #expect(overview.running != nil, "the session is recorded")
        try await bench.data.tracker().stop(app: .googleDocs)

        // In the morning Ryan opens Nightcue.
        try await bench.data.coordinator().appWasOpened()
        try await bench.beginSession()
        #expect(bench.player.playing != nil)
        try await bench.data.tracker().stop(app: .googleDocs)
        await old.endNight()
    }

    // MARK: Delete everything

    @Test(.timeLimit(.minutes(1))) func everythingIsDeletedDuringANight() async throws {
        let bench = try Bench()
        try await bench.study()
        try await bench.startNight()
        try await bench.playOneCue()
        #expect(!bench.filesWithTheName().isEmpty)
        #expect(bench.files.contains { $0.hasSuffix("sleep.json") })
        try await bench.data.deleteEverything()
        #expect(!bench.engine.isNoisePlaying && bench.player.playing == nil)
        #expect(bench.filesWithTheName().isEmpty, "at once, not at the next opening")
        try await bench.expectNothingLeft()
        // And everything works again.
        try await bench.study()
        try await bench.startNight()
        #expect(bench.planned?.history.isEmpty == true)
        #expect(bench.planned?.sessions.count == 1)
        try await bench.data.coordinator().endNight()
    }

    @Test(.timeLimit(.minutes(1))) func aLoopEndsWithTheDeletion() async throws {
        let bench = try Bench()
        try await bench.beginStudying()
        try await bench.data.deleteEverything()
        #expect(bench.player.playing == nil)
        try await bench.expectNothingLeft()
    }

    /// The engine may hold a cue for a moment after the end, and with it the store.
    @Test(.timeLimit(.minutes(1))) func theDeletionWaitsForACueOnItsWay() async throws {
        let bench = try Bench()
        try await bench.study()
        try await bench.startNight()
        await bench.hold.arm()
        try await bench.playOneCue()
        while await bench.hold.count == 0 { await Task.yield() }
        let data = bench.data
        let deleting = Task { try await data.deleteEverything() }
        try await Task.sleep(for: .milliseconds(1_500))
        await bench.hold.open()
        try await deleting.value
        try await bench.expectNothingLeft()
    }

    #if os(iOS)
    /// Task 14a. iOS ended the app during the night and starts it again: for an automation without a screen, and
    /// only when the user opens it with one that is active.
    @Test(.timeLimit(.minutes(1))) func onlyAnActiveSceneSaysThatTheAppWasOpened() async throws {
        let bench = try Bench()
        try await bench.study()
        try await bench.startNight()
        let old = try await bench.data.coordinator()
        bench.restart()
        let sound = try await bench.data.coordinator().studySound
        for phase in [ScenePhase.background, .inactive] {
            await AppRoot.sceneChanged(to: phase, in: bench.data)
            await #expect(throws: NightCoordinatorError.studySoundNotAllowed) {
                try await sound.start(signature: sigA, mode: .alone)
            }
        }
        await AppRoot.sceneChanged(to: .active, in: bench.data)
        try await sound.start(signature: sigA, mode: .alone)
        #expect(bench.player.playing == sigA)
        await sound.stop()
        await old.endNight()
    }
    #endif

    /// Somebody holds the tracker for good. The user is told, and the next start of the app finishes it.
    @Test(.timeLimit(.minutes(1))) func aDeletionThatFailsIsFinishedAtTheNextStart() async throws {
        let bench = try Bench()
        try await bench.study()
        do {
            let held = try await bench.data.tracker()
            await #expect(throws: NightcueStoresError.self) {
                try await bench.data.deleteEverything()
            }
            // Nobody gets at what should be gone.
            await #expect(throws: (any Error).self) { try await bench.data.subjects() }
            // Also not after a new start of the app, if the rest still can't be removed.
            bench.restart()
            await #expect(throws: NightcueStoresError.self) { try await bench.data.subjects() }
            await #expect(throws: NightcueStoresError.self) { try await bench.data.coordinator() }
            withExtendedLifetime(held) {}
        }
        try await bench.expectNothingLeft()
    }

    /// Task 12g. As on a full phone, where the app can't write its mark: nothing can be added to the folder. The sleep goes
    /// first, so that it can't be left behind by a deletion that nobody knows of after a new start.
    @Test(.timeLimit(.minutes(1))) func withoutAMarkTheSleepGoesFirst() async throws {
        let bench = try Bench()
        try await bench.study()
        try await bench.startNight()
        try await bench.data.coordinator().endNight()
        #expect(bench.files.contains { $0.hasSuffix("sleep.json") })
        try bench.setRights(0o500)
        defer { try? bench.setRights(0o700) }
        do {
            let held = try await bench.data.tracker()
            await #expect(throws: NightcueStoresError.self) {
                try await bench.data.deleteEverything()
            }
            #expect(!bench.files.contains { $0.hasSuffix("deletion-due") })
            #expect(!bench.files.contains { $0.hasSuffix("sleep.json") }, "\(bench.files)")
            #expect(!bench.filesWithTheName().isEmpty, "the store is whole")
            // This app still knows that it isn't done.
            await #expect(throws: (any Error).self) { try await bench.data.subjects() }
            withExtendedLifetime(held) {}
        }
        // The next start can't know of it. It opens what is there, and a second try deletes it.
        bench.restart()
        #expect(try await bench.data.subjects().all().map(\.name) == [name])
        try bench.setRights(0o700)
        try await bench.data.deleteEverything()
        try await bench.expectNothingLeft()
    }

    /// The files of a deletion that the app didn't live to finish.
    @Test(.timeLimit(.minutes(1))) func aSleepLeftBehindIsDeletedToo() async throws {
        let bench = try Bench()
        try await bench.study()
        try await bench.startNight()
        try await bench.data.coordinator().endNight()
        let sleep = try #require(bench.files.first { $0.hasSuffix("sleep.json") })
        let folder = bench.folder.appending(path: sleep).deletingLastPathComponent()
        // As an atomic write that was cut short may leave it.
        try Data("half".utf8).write(to: folder.appending(path: "sleep.json.sb-1234"))
        try await bench.data.deleteEverything()
        #expect(!FileManager.default.fileExists(atPath: folder.path), "\(bench.files)")
    }

    /// Task 12h. The player never answers a start. The tracker, the gate and the deletion all give up on it after a while.
    /// The app still has one player afterwards, so a night waits until that start is answered.
    @Test(.timeLimit(.minutes(2))) func aStartThatHangsOutlivesNoDeletionUnseen() async throws {
        let bench = try Bench()
        try await bench.beginStudying()
        try await bench.data.tracker().stop(app: .googleDocs)
        await bench.playerHold.arm()
        let begin = ContinuousClock.now
        do {
            let tracker = try await bench.data.tracker()
            // It is recorded in silence.
            try await tracker.start(app: .googleDocs, mode: .alone)
        }
        try await bench.data.deleteEverything()
        #expect(ContinuousClock.now - begin < .seconds(60))
        #expect(bench.filesWithTheName().isEmpty)

        await #expect(throws: NightCoordinatorError.studySoundNotStopped) {
            try await bench.data.coordinator().prepare()
        }
        #expect(!bench.engine.isNoisePlaying)

        // It comes after all: silenced, and everything works again.
        await bench.playerHold.open()
        while true {
            do {
                try await bench.data.coordinator().prepare()
                break
            } catch NightCoordinatorError.studySoundNotStopped { try Task.checkCancellation() }
        }
        #expect(bench.player.playing == nil)
        try await bench.data.coordinator().leave()
        try await bench.expectNothingLeft()
    }

    /// The tracker gives up on a start, and the gate behind it stops the loop that comes later.
    @Test(.timeLimit(.minutes(1))) func aLoopThatComesAfterItsSessionIsSilenced() async throws {
        let bench = try Bench()
        try await bench.beginStudying()
        let tracker = try await bench.data.tracker()
        try await tracker.stop(app: .googleDocs)
        await bench.playerHold.arm()
        try await tracker.start(app: .googleDocs, mode: .alone)
        try await tracker.stop(app: .googleDocs)
        let starts = bench.player.calls.count
        await bench.playerHold.open()
        while bench.player.calls.count < starts + 2 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(bench.player.playing == nil)
        // The next session is heard.
        try await tracker.start(app: .googleDocs, mode: .alone)
        #expect(bench.player.playing != nil)
        try await tracker.stop(app: .googleDocs)
        #expect(bench.player.playing == nil)
    }

    /// A healthy store can fail to open, for example before the first unlock.
    @Test(.timeLimit(.minutes(1))) func aStoreThatDoesNotOpenIsNeverDeleted() async throws {
        let bench = try Bench()
        try await bench.study()
        let file = try #require(
            bench.files.first { $0.hasSuffix(".store") }.map { bench.folder.appending(path: $0) })
        bench.restart()
        try await untilClosed(file)
        let damaged = Data(repeating: 7, count: 5_000)
        try damaged.write(to: file)
        for _ in 0..<2 {
            await #expect(throws: (any Error).self) { try await bench.data.tracker() }
            await #expect(throws: (any Error).self) { try await bench.data.coordinator() }
        }
        #expect(try Data(contentsOf: file) == damaged)
        // Only the user's wish deletes it.
        try await bench.data.deleteEverything()
        try await bench.expectNothingLeft()
    }

    // MARK: One entry that can't be read. Task 20b.

    /// The night goes on after its record was deleted, but nobody knows how many cues it had: none any more.
    @Test(.timeLimit(.minutes(1))) func aDamagedNightIsNamedAndGoesWithoutNewCues() async throws {
        let bench = try Bench()
        try await bench.study()
        try await bench.startNight()
        try await bench.playOneCue()
        let night = try #require(await bench.data.coordinator().plan?.night)
        try await bench.data.coordinator().endNight()
        bench.restart()
        #expect(try bench.run("UPDATE ZNIGHTRECORD SET ZCONTENT = x'07'") == 1)
        bench.clock.advance(by: 60 * minute)
        await #expect(throws: NightCoordinatorError.studyDataUnreadable) {
            try await bench.data.coordinator().prepare()
        }
        let entries = try await bench.data.entriesThatBlockTheNight()
        #expect(entries.map(\.kind) == [.night])
        #expect(entries.first?.date == night)
        // Asking deletes nothing.
        #expect(try bench.run("SELECT COUNT(*) FROM ZNIGHTRECORD") == 1)

        try await bench.data.delete(try #require(entries.first))
        #expect(try await bench.data.entriesThatBlockTheNight().isEmpty)
        try await bench.startNight()
        #expect(try await bench.data.coordinator().plan?.maxCueTime == 0)
        #expect(bench.planned?.sessions.count == 1)
        try await bench.data.coordinator().endNight()
    }

    /// Two sessions of today and one of last week can't be read. The old one blocks nothing, so it isn't named.
    @Test(.timeLimit(.minutes(1))) func onlyTheChosenSessionOfTodayGoes() async throws {
        let bench = try Bench()
        try await bench.study()
        bench.clock.advance(by: 7 * 24 * 60 * minute)
        var starts: [Date] = []
        for _ in 1...2 {
            starts.append(bench.clock.now)
            try await bench.beginSession()
            try await bench.pass(minutes: 30)
            try await bench.data.tracker().stop(app: .googleDocs)
            bench.clock.advance(by: 10 * minute)
        }
        bench.restart()
        #expect(try bench.run("UPDATE ZSESSIONRECORD SET ZCONTENT = x'07'") == 3)
        // Past midnight, in the same study day.
        bench.clock.advance(by: 180 * minute)

        var entries = try await bench.data.entriesThatBlockTheNight()
        #expect(entries.map(\.kind) == [.session, .session])
        #expect(entries.map(\.date) == starts)
        try await bench.data.delete(try #require(entries.first))
        entries = try await bench.data.entriesThatBlockTheNight()
        #expect(entries.map(\.date) == [starts[1]])
        await #expect(throws: NightCoordinatorError.studyDataUnreadable) {
            try await bench.data.coordinator().prepare()
        }
        try await bench.data.delete(try #require(entries.first))
        #expect(try await bench.data.entriesThatBlockTheNight().isEmpty)
        #expect(try bench.run("SELECT COUNT(*) FROM ZSESSIONRECORD") == 1, "the old one stays")
        try await bench.startNight()
        // Nothing of tonight's cue time was lost with a session.
        #expect(try await bench.data.coordinator().plan?.maxCueTime == 1_800)
        try await bench.data.coordinator().endNight()
    }

    /// Nobody can say to which day it belongs, so it blocks every night, and tonight gets no cues in doubt.
    @Test(.timeLimit(.minutes(1))) func aNightWithoutADateIsNamedToo() async throws {
        let bench = try Bench()
        try await bench.study()
        try await bench.startNight()
        try await bench.data.coordinator().endNight()
        bench.restart()
        try bench.run("UPDATE ZNIGHTRECORD SET ZCONTENT = x'07', ZNIGHT = x'07'")
        bench.clock.advance(by: 24 * 60 * minute)
        let entries = try await bench.data.entriesThatBlockTheNight()
        #expect(entries.map(\.kind) == [.night])
        #expect(entries.count == 1 && entries.first?.date == nil)
        try await bench.data.delete(try #require(entries.first))
        try await bench.startNight()
        #expect(try await bench.data.coordinator().plan?.maxCueTime == 0)
        try await bench.data.coordinator().endNight()
    }

    @Test(.timeLimit(.minutes(1))) func nothingSingleIsDeletedDuringANight() async throws {
        let bench = try Bench()
        try await bench.study()
        try await bench.startNight()
        try bench.damageTheSessions()
        let entry = try #require(try await bench.data.entriesThatBlockTheNight().first)
        await #expect(throws: NightAudioError.alreadyRunning) { try await bench.data.delete(entry) }
        #expect(try await bench.data.coordinator().isNightRunning)
        #expect(try bench.run("SELECT COUNT(*) FROM ZSESSIONRECORD") == 1)
        try await bench.data.coordinator().endNight()
        try await bench.data.delete(entry)
        #expect(try bench.run("SELECT COUNT(*) FROM ZSESSIONRECORD") == 0)
    }

    /// A store that can't be opened isn't one damaged entry. It throws, so that no screen shows "nothing found".
    @Test(.timeLimit(.minutes(1))) func aStoreThatDoesNotOpenNamesNothing() async throws {
        let bench = try Bench()
        try await bench.study()
        let file = try #require(
            bench.files.first { $0.hasSuffix(".store") }.map { bench.folder.appending(path: $0) })
        bench.restart()
        try await untilClosed(file)
        let damaged = Data(repeating: 7, count: 5_000)
        try damaged.write(to: file)
        await #expect(throws: (any Error).self) {
            try await bench.data.entriesThatBlockTheNight()
        }
        #expect(try Data(contentsOf: file) == damaged)
    }
}

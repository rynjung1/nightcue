import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
import Synchronization
import Testing

// Task 20a. What the acceptance tests don't reach: the order of the writes, a slow memory, and which starts share the
// record that was deleted.

private let sigA = SignatureID(rawValue: "sig-01")
private let ceiling = DBFS(value: -40)
private let ten = Date(timeIntervalSince1970: 1_749_592_800)  // 2025-06-10, 22:00 UTC
private let hour = 3_600.0
/// The `plan.night` of that day.
private let tonight = ten - 4 * hour

/// Holds calls until the test lets them go on, from the moment it is armed.
private actor Hold {
    private var isArmed = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    var count: Int { waiting.count }
    func arm() { isArmed = true }
    func pass() async {
        if isArmed { await withCheckedContinuation { waiting.append($0) } }
    }
    func open() {
        isArmed = false
        for waiter in waiting { waiter.resume() }
        waiting = []
    }
    /// Lets later calls pass, and goes on holding those that wait.
    func holdOnlyThese() { isArmed = false }
}

private final class App: Sendable {
    let clock = FakeClock(now: ten)
    let sleep: Mutex<SleepStart?>
    let isUnreadable = Mutex(false)
    let loading = Hold()
    let saving = Hold()
    /// Every wait of the coordinator: the 12 hours of a night, and the 10 seconds of a note.
    let waits = Hold()
    let zone = Mutex(TimeZone.gmt)
    let deletions = Mutex(0)
    let nights = FakeNightLogStore()
    let coordinator: NightCoordinator

    init(_ sleep: SleepStart? = nil) {
        self.sleep = Mutex(sleep)
        let box = Box()
        let engine = FakeNightAudioEngine()
        let waits = waits
        let begin = ContinuousClock.now
        coordinator = NightCoordinator(
            engine: engine, hearingCheck: FakeHearingCheck(levelWhenHeard: ceiling, engine: engine),
            studySound: FakeStudySoundPlayer(), microphoneIsAllowed: { true },
            studyData: StudyData(
                settle: {}, usableSessions: { _, _ in [] }, subjects: FakeSubjectStore(),
                nights: nights),
            planner: DatedPlanner(), maxCueTime: { 1_800 }, clock: clock,
            sleepMemory: SleepMemory(
                load: { try await box.app?.load() }, save: { try await box.app?.save($0) }),
            sleepSignal: FakeSleepSignalSource(script: []),
            makeController: { FakeCueController(plan: $0) },
            calendar: {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = box.app?.zone.withLock { $0 } ?? .gmt
                return calendar
            },
            now: { begin },
            wait: { _ in
                await waits.pass()
                try Task.checkCancellation()
            })
        box.set(self)
    }

    private final class Box: Sendable {
        private struct State { weak var app: App? }
        private let state = Mutex(State())
        var app: App? { state.withLock { $0.app } }
        func set(_ app: App) { state.withLock { $0.app = app } }
    }

    private func load() async throws -> SleepStart? {
        await loading.pass()
        if isUnreadable.withLock({ $0 }) { throw CocoaError(.fileReadCorruptFile) }
        return sleep.withLock { $0 }
    }
    private func save(_ new: SleepStart) async throws {
        await saving.pass()
        // As the file does, so what can't be written throws here too.
        let data = try JSONEncoder().encode(new)
        let read = try JSONDecoder().decode(SleepStart.self, from: data)
        sleep.withLock { $0 = read }
        isUnreadable.withLock { $0 = false }
    }

    func openStartNight(_ hours: Double) async throws {
        clock.set(ten + hours * hour)
        await waits.arm()
        try await coordinator.prepare()
        try await coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
        _ = try await coordinator.hearingCheck.heard()
    }

    /// The cue time of a night that starts now and ends at once.
    func night() async throws -> TimeInterval {
        try await coordinator.startNight(noiseLevel: DBFS(value: -50))
        let plan = try #require(await coordinator.plan)
        await coordinator.endNight()
        await waits.open()
        return plan.maxCueTime
    }

    func night(_ hours: Double) async throws -> TimeInterval {
        try await openStartNight(hours)
        return try await night()
    }

    func remove(_ night: Date?, at hours: Double) async throws {
        clock.set(ten + hours * hour)
        await waits.arm()
        try await coordinator.removeNight(night) {
            self.deletions.withLock { $0 += 1 }
            try await self.nights.deleteAll()
        }
        await waits.open()
    }
}

/// Plans for the night it is asked for, always with 30 minutes.
private struct DatedPlanner: NightPlanning {
    func plan(
        night: Date, sessions: [StudySession], subjects: [Subject], history: [NightSummary],
        ceiling: DBFS
    ) -> NightPlan {
        NightPlan(
            night: night, cued: [], uncuedControl: nil, isAdaptationNight: false,
            controlSignature: sigA, cueWindow: 900...10_800, cueInterval: 10, maxCueTime: 1_800,
            ceiling: ceiling)
    }
}

private func waitUntil(_ isTrue: () async -> Bool) async throws {
    while !(await isTrue()) {
        try Task.checkCancellation()
        await Task.yield()
    }
}

@Suite(.timeLimit(.minutes(1))) struct RemovedNightUnitTests {
    /// Start Night is open, and its level heard, when the record goes.
    @Test func aStartNightThatIsOpenCountsWithIt() async throws {
        let app = App()
        #expect(try await app.night(0) == 1_800)
        try await app.openStartNight(1)
        try await app.remove(tonight, at: 1)
        #expect(try await app.night() == 0)
    }

    /// It began at 22:00, and is a sleep of that evening also after 04:00. The next evening is not.
    @Test(arguments: [tonight, nil]) func aSleepOverFourGetsNoMore(_ night: Date?) async throws {
        let app = App()
        #expect(try await app.night(0) == 1_800)
        try await app.remove(night, at: 6.5)
        #expect(try await app.night(7) == 0)
        #expect(app.sleep.withLock { $0?.night } == tonight)
        #expect(try await app.night(24) == 1_800)
    }

    /// Nothing tells when the sleep began: the file is damaged, was never written, or knows only the day before or a
    /// nap. 16:00 is 12 hours after the last moment at which it could have begun.
    @Test(arguments: [
        nil, SleepStart(night: tonight - 24 * hour, start: ten - 24 * hour),
        SleepStart(night: tonight, start: ten - 9 * hour),
    ])
    func aSleepThatIsNotRememberedGetsNoMoreEither(_ remembered: SleepStart?) async throws {
        for isDamaged in [false, true] {
            let app = App(remembered)
            app.isUnreadable.withLock { $0 = isDamaged }
            try await app.remove(tonight, at: 6.5)
            #expect(app.deletions.withLock { $0 } == 1, "a damaged file is replaced")
            #expect(try await app.night(7) == 0)
            #expect(try await app.night(7.5) == 0, "the second one goes on with it")
            #expect(try await app.night(24) == 1_800)

            let later = App(remembered)
            try await later.remove(tonight, at: 6.5)
            #expect(try await later.night(18) == 1_800)
        }
    }

    /// Whichever goes last, tonight's stays the one that counts.
    @Test func anOlderNightDoesNotTakeThePlaceOfTonight() async throws {
        let app = App()
        #expect(try await app.night(0) == 1_800)
        try await app.remove(tonight, at: 1)
        try await app.remove(tonight - 72 * hour, at: 1)
        #expect(app.sleep.withLock { $0?.removedNight } == tonight)
        #expect(try await app.night(1.5) == 0)
    }

    /// A date that can't be right, or can't even be written, counts as the present night.
    @Test(arguments: [
        ten + 1_000 * hour, Date(timeIntervalSince1970: .nan), Date(timeIntervalSince1970: 1e300),
        Date(timeIntervalSince1970: -1e300), Date(timeIntervalSince1970: .infinity), .distantPast,
    ])
    func aDateThatCanNotBeRightIsThePresentNight(_ night: Date) async throws {
        let app = App()
        #expect(try await app.night(0) == 1_800)
        try await app.remove(night, at: 1)
        #expect(app.sleep.withLock { $0?.removedNight } == tonight)
        #expect(try await app.night(1.5) == 0)
        #expect(try await app.night(24) == 1_800)
    }

    /// The memory only knows the evening, as saving the sleep after it failed. A start could belong to either.
    @Test func aLaterNightThatWasMissedCountsToo() async throws {
        let app = App()
        #expect(try await app.night(0) == 1_800)
        try await app.remove(tonight + 24 * hour, at: 10)
        #expect(try await app.night(11) == 0)
    }

    /// After a flight, a study day can hold two dates. The later one still has its record.
    @Test func twoDatesInOneStudyDayAreOneNight() async throws {
        let app = App()
        try await app.nights.save(
            NightSummary(
                plan: DatedPlanner().plan(
                    night: tonight + hour, sessions: [], subjects: [], history: [], ceiling: ceiling
                ),
                lightsOut: ten - 9 * hour, sleepOnset: nil, cues: [], stops: [], healthStages: []))
        await app.waits.arm()
        try await app.coordinator.removeNight(tonight) {}
        #expect(try await app.night(0) == 0)
        #expect(app.sleep.withLock { $0?.night } == tonight + hour)
    }

    /// A nap in Toronto, whose 18:00 is 23:00 in London. The night there would have shared its record.
    @Test func aNapBeforeAFlightLeavesNoCues() async throws {
        let app = App()
        let toronto = try #require(TimeZone(identifier: "America/Toronto"))
        let london = try #require(TimeZone(identifier: "Europe/London"))
        app.zone.withLock { $0 = toronto }
        #expect(try await app.night(-7) == 1_800)
        app.zone.withLock { $0 = london }
        try await app.remove(ten, at: -1)
        #expect(try await app.night(0.5) == 0)
        #expect(app.sleep.withLock { $0?.night } == ten, "the date it had with the record")
    }

    /// An end that is still being written comes first, and the note keeps it.
    @Test func theNoteWaitsForTheEndBeforeIt() async throws {
        let app = App()
        try await app.openStartNight(0)
        try await app.coordinator.startNight(noiseLevel: DBFS(value: -50))
        await app.saving.arm()
        let ending = Task { await app.coordinator.endNight() }
        try await waitUntil { await app.saving.count == 1 }
        let removing = Task { try await app.remove(tonight, at: 1) }
        for _ in 0..<100 { await Task.yield() }
        #expect(app.deletions.withLock { $0 } == 0)
        await app.saving.open()
        await ending.value
        try await removing.value
        let sleep = try #require(app.sleep.withLock { $0 })
        #expect(sleep.openNight == nil && sleep.removedNight == tonight && sleep.start == ten)
    }

    /// It gives up, deletes nothing, also not later, and holds up nothing after it.
    @Test(arguments: [false, true]) func aMemoryThatHangsDeletesNothing(_ isLoading: Bool)
        async throws
    {
        let app = App()
        let hold = isLoading ? app.loading : app.saving
        await hold.arm()
        await app.waits.arm()
        let removing = Task { try await app.coordinator.removeNight(tonight) { Issue.record() } }
        try await waitUntil {
            let isHeld = await hold.count == 1
            let isWaiting = await app.waits.count == 1
            return isHeld && isWaiting
        }
        await app.waits.open()
        await #expect(throws: NightCoordinatorError.removalNotRemembered) {
            try await removing.value
        }
        await hold.open()
        try await app.remove(tonight, at: 1)
        #expect(app.deletions.withLock { $0 } == 1)
        #expect(try await app.night(1.5) == 0)
    }

    /// The app was opened, and that reading is slow. Start Night's own reading failed. The slow one answers while the
    /// note is saved, and knows the sleep.
    @Test func aSlowReadingDoesNotLoseTheNote() async throws {
        let app = App(SleepStart(night: tonight, start: ten, openNight: ten))
        await app.loading.arm()
        let opening = Task { await app.coordinator.appWasOpened() }
        try await waitUntil { await app.loading.count == 1 }
        await app.loading.holdOnlyThese()
        app.isUnreadable.withLock { $0 = true }
        await app.saving.arm()
        let removing = Task { try await app.remove(tonight, at: 1) }
        try await waitUntil { await app.saving.count == 1 }
        app.isUnreadable.withLock { $0 = false }
        await app.loading.open()
        // The slow answer has arrived once the end that it was for is done waiting.
        for _ in 0..<1_000 { await Task.yield() }
        #expect(app.deletions.withLock { $0 } == 0)
        await app.saving.open()
        try await removing.value
        await opening.value
        // What the next start of the app would find.
        let sleep = try #require(app.sleep.withLock { $0 })
        #expect(sleep.removedNight == tonight && sleep.start == ten)
        #expect(try await app.night(1.5) == 0)
    }

    /// Everything is being deleted: the note isn't written, or if it is, the record stays for that deletion.
    @Test func closingMeanwhileDeletesNothing() async throws {
        let app = App()
        await app.saving.arm()
        await app.waits.arm()
        let removing = Task { try await app.coordinator.removeNight(tonight) { Issue.record() } }
        try await waitUntil { await app.saving.count == 1 }
        let closing = Task { await app.coordinator.close() }
        for _ in 0..<100 { await Task.yield() }
        await app.saving.open()
        await closing.value
        await #expect(throws: NightCoordinatorError.closed) { try await removing.value }
    }

    @Test func aCancelledRemovalDeletesNothing() async throws {
        let app = App()
        let removing = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await app.coordinator.removeNight(tonight) { Issue.record() }
        }
        await #expect(throws: CancellationError.self) { try await removing.value }
        #expect(app.sleep.withLock { $0 } == nil)
    }

    /// The file of a version before this one, and the new one.
    @Test func aFileWithoutTheNewDateIsRead() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "nightcue-\(UUID())")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "sleep.json")
        try Data(#"{"night": 1000, "start": 2000}"#.utf8).write(to: file)
        var sleep = try #require(try await SleepMemory(file: file).load())
        #expect(sleep.removedNight == nil)
        sleep.removedNight = tonight
        try await SleepMemory(file: file).save(sleep)
        #expect(try await SleepMemory(file: file).load() == sleep)
    }
}

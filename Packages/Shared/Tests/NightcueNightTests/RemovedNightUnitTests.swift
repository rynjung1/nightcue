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
    /// Lets go those that wait, and holds the calls after them.
    func rearm() {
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
    let isFull = Mutex(false)
    let loading = Hold()
    let saving = Hold()
    /// Every wait of the coordinator: the 12 hours of a night, and the 10 seconds of a note.
    let waits = Hold()
    let zone = Mutex(TimeZone.gmt)
    /// The user's setting.
    let cueTime = Mutex<TimeInterval>(1_800)
    let deletions = Mutex(0)
    let nights: FakeNightLogStore
    let coordinator: NightCoordinator

    init(_ sleep: SleepStart? = nil, nights: FakeNightLogStore = FakeNightLogStore()) {
        self.sleep = Mutex(sleep)
        self.nights = nights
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
            planner: DatedPlanner(), maxCueTime: { box.app?.cueTime.withLock { $0 } ?? 1_800 },
            clock: clock,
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
        if isFull.withLock({ $0 }) { throw CocoaError(.fileWriteOutOfSpace) }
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

    /// The note is made again, but the phone is full by then.
    @Test func aSecondNoteThatFailsDeletesNothing() async throws {
        let app = App(SleepStart(night: tonight, start: ten, openNight: ten))
        await app.loading.arm()
        let opening = Task { await app.coordinator.appWasOpened() }
        try await waitUntil { await app.loading.count == 1 }
        await app.loading.holdOnlyThese()
        app.isUnreadable.withLock { $0 = true }
        await app.saving.arm()
        await app.waits.arm()
        let removing = Task { try await app.coordinator.removeNight(tonight) { Issue.record() } }
        try await waitUntil { await app.saving.count == 1 }
        app.isUnreadable.withLock { $0 = false }
        await app.loading.open()
        for _ in 0..<1_000 { await Task.yield() }
        // Only the first one gets through.
        await app.saving.rearm()
        try await waitUntil { await app.saving.count == 1 }
        app.isFull.withLock { $0 = true }
        await app.saving.open()
        await #expect(throws: NightCoordinatorError.removalNotRemembered) {
            try await removing.value
        }
        await opening.value
        app.isFull.withLock { $0 = false }
        try await app.remove(tonight, at: 1)
        #expect(app.deletions.withLock { $0 } == 1)
        #expect(try await app.night(1.5) == 0)
    }

    /// The record of tonight was deleted, and then the file that says so was damaged. Another start of the app, also
    /// after the night went on without cues, and with a record of that.
    @Test(arguments: [false, true]) func anUnreadableFileDoesNotBringTheCuesBack(_ wentOn: Bool)
        async throws
    {
        let app = App()
        #expect(try await app.night(0) == 1_800)
        try await app.remove(tonight, at: 1)
        if wentOn { #expect(try await app.night(1.5) == 0) }
        #expect(try await app.nights.nights(last: 9).count == (wentOn ? 1 : 0))

        let next = App(app.sleep.withLock { $0 }, nights: app.nights)
        next.isUnreadable.withLock { $0 = true }
        #expect(try await next.night(2) == 0)
        #expect(try await next.night(2.5) == 0, "the file can be read again, and says so")
        #expect(try await next.night(24) == 1_800)
    }

    /// A readable record tells what was used. No file at all means that nothing is known, and costs nothing.
    @Test func onlyAnUnreadableFileWithoutARecordCostsTheCues() async throws {
        let app = App()
        #expect(try await app.night(0) == 1_800)
        let next = App(nights: app.nights)
        next.isUnreadable.withLock { $0 = true }
        #expect(try await next.night(1) == 1_800)
        #expect(try await App().night(1) == 1_800)
    }

    /// The record went under a wrong date in Toronto, and the start after it could write no note. In London the same
    /// sleep still gets nothing. The next evening there is normal, also after a new start of the app.
    @Test(arguments: [false, true]) func aLostNoteAndAFlightCostOneNight(_ isNewStart: Bool)
        async throws
    {
        let toronto = try #require(TimeZone(identifier: "America/Toronto"))
        let london = try #require(TimeZone(identifier: "Europe/London"))
        let first = App()
        first.zone.withLock { $0 = toronto }
        #expect(try await first.night(4) == 1_800)
        try await first.remove(tonight - 1_000 * hour, at: 5)
        let file = first.sleep.withLock { $0 }

        let second = App(file, nights: first.nights)
        second.zone.withLock { $0 = toronto }
        second.isFull.withLock { $0 = true }
        #expect(try await second.night(5.5) == 0)
        #expect(second.sleep.withLock { $0 } == file, "nothing was written down")

        let third = App(file, nights: first.nights)
        third.zone.withLock { $0 = london }
        #expect(try await third.night(13) == 0)
        #expect(third.sleep.withLock { $0?.removedNight } == ten, "18:00 in Toronto")

        let next = isNewStart ? App(third.sleep.withLock { $0 }, nights: first.nights) : third
        next.zone.withLock { $0 = london }
        #expect(try await next.night(23) == 1_800)
    }

    /// The first night of the study day had cue time, so its record still tells what is left.
    @Test(arguments: [false, true]) func aSettingOfZeroForALaterStartTakesNothing(
        _ isNewStart: Bool
    ) async throws {
        let app = App()
        #expect(try await app.night(0) == 1_800)
        var record = try #require(try await app.nights.nights(last: 1).last)
        record.cues = (1...3).map {
            CueEvent(time: ten + Double($0) * 10, signatureID: sigA, level: ceiling, pDeep: 0.9)
        }
        try await app.nights.save(record)

        app.cueTime.withLock { $0 = 0 }
        #expect(try await app.night(1) == 0)
        #expect(app.sleep.withLock { $0 } != nil)

        let third = isNewStart ? App(app.sleep.withLock { $0 }, nights: app.nights) : app
        third.cueTime.withLock { $0 = 1_800 }
        #expect(try await third.night(2) == 1_770, "three cues of 10 seconds are used")
        #expect(try #require(third.sleep.withLock { $0 }).removedNight == nil)
    }

    /// A record whose planned cue time makes no sense tells nothing about what was used.
    @Test(arguments: [TimeInterval.nan, -1, 0]) func aCueTimeThatIsNoneCountsAsLost(
        _ planned: TimeInterval
    ) async throws {
        let app = App()
        var plan = DatedPlanner().plan(
            night: tonight, sessions: [], subjects: [], history: [], ceiling: ceiling)
        plan.maxCueTime = planned
        try await app.nights.save(
            NightSummary(
                plan: plan, lightsOut: ten, sleepOnset: nil, cues: [], stops: [], healthStages: []))
        #expect(try await app.night(1) == 0)
        #expect(app.sleep.withLock { $0?.removedNight } == tonight)
        #expect(try await app.night(24) == 1_800)
    }

    /// Deleting an older record replaces the unreadable file, which may have named tonight.
    @Test(arguments: [1, 7]) func anOlderNightDoesNotHideWhatCouldNotBeRead(_ hours: Double)
        async throws
    {
        let app = App()
        app.isUnreadable.withLock { $0 = true }
        try await app.remove(tonight - 72 * hour, at: hours)
        #expect(try await app.night(hours + 0.5) == 0)
    }

    /// The record of a nap or of the evening went under a wrong date. Also the second start after it gets nothing, though
    /// it finds a record again. The next evening does.
    @Test(arguments: [-9.0, 0]) func aMissingRecordCostsTheWholeStudyDay(_ first: Double)
        async throws
    {
        let app = App()
        #expect(try await app.night(first) == 1_800)
        try await app.remove(tonight - 1_000 * hour, at: 0.5)
        #expect(try await app.night(1) == 0)
        #expect(try await app.night(1.5) == 0)
        #expect(try await app.night(24) == 1_800)
    }

    /// The nap was in Toronto, whose date is 23:00 in London, so the night there gets another date.
    @Test func aMissingNapCountsAfterAFlightToo() async throws {
        let app = App()
        let toronto = try #require(TimeZone(identifier: "America/Toronto"))
        let london = try #require(TimeZone(identifier: "Europe/London"))
        app.zone.withLock { $0 = toronto }
        #expect(try await app.night(-7) == 1_800)
        app.zone.withLock { $0 = london }
        try await app.remove(tonight - 1_000 * hour, at: -1)
        #expect(try await app.night(0.5) == 0)
        #expect(app.sleep.withLock { $0?.night } != ten)
    }

    /// In Toronto the study day of 8 March 2025 has 23 hours, and that of 1 November 25. The sleep isn't remembered, so
    /// a start up to 16:00 of the next day may still belong to it.
    @Test(arguments: [(1_741_478_400.0, 8.0), (1_762_038_000, 10)])
    func theDayMayHave23Or25Hours(_ seven: Double, _ untilFour: Double) async throws {
        let from = Date(timeIntervalSince1970: seven).timeIntervalSince(ten) / hour
        for (time, expected) in [
            (untilFour + 0.1, 0.0), (untilFour + 11.9, 0), (untilFour + 12.1, 1_800),
        ] {
            let app = App()
            app.zone.withLock { $0 = TimeZone(identifier: "America/Toronto") ?? .gmt }
            // Its date is 18:00.
            try await app.remove(ten + (from - 1) * hour, at: from + 1)
            #expect(try await app.night(from + time) == expected, "\(time)")
        }
    }

    /// It holds up neither the end of everything nor, for ever, the next Start Night.
    @Test(arguments: [false, true]) func aDeletionThatHangsHoldsUpNothing(_ isNight: Bool)
        async throws
    {
        let app = App()
        let hold = Hold()
        await hold.arm()
        await app.waits.arm()
        @Sendable func remove() async throws {
            if isNight {
                try await app.coordinator.removeNight(tonight) { await hold.pass() }
            } else {
                try await app.coordinator.removeSession { await hold.pass() }
            }
        }
        let first = Task { try await remove() }
        try await waitUntil { await hold.count == 1 }
        // The limit of the note may wait too.
        try await waitUntil { await app.waits.count >= 1 }
        for _ in 0..<100 { await Task.yield() }
        await app.waits.open()
        await #expect(throws: NightCoordinatorError.removalNotFinished) { try await first.value }
        #expect(try await app.night(1) == (isNight ? 0 : 1_800))

        await app.waits.arm()
        let second = Task { try await remove() }
        try await waitUntil { await hold.count == 2 }
        await app.coordinator.close()
        await #expect(throws: NightCoordinatorError.closed) { try await second.value }
        await hold.open()
    }

    @Test func aSessionGoesOnlyWithoutANight() async throws {
        let app = App()
        try await app.openStartNight(0)
        try await app.coordinator.startNight(noiseLevel: DBFS(value: -50))
        await #expect(throws: NightAudioError.alreadyRunning) {
            try await app.coordinator.removeSession { Issue.record() }
        }
        await app.coordinator.endNight()
        try await app.coordinator.removeSession { app.deletions.withLock { $0 += 1 } }
        #expect(app.deletions.withLock { $0 } == 1)
        #expect(try await app.night(1) == 1_800, "it costs no cues")
        await app.coordinator.close()
        await #expect(throws: NightCoordinatorError.closed) {
            try await app.coordinator.removeSession { Issue.record() }
        }
    }

    /// The same day that a start reads: after 04:00 still that of the sleep which goes on.
    @Test func theStudyDayIsThatOfAStartNow() async throws {
        let app = App()
        app.clock.set(ten)
        let day = (tonight - 14 * hour)..<(tonight + 10 * hour)
        #expect(await app.coordinator.studyDay() == day)
        #expect(app.sleep.withLock { $0 } == nil, "asking changes nothing")
        _ = try await app.night(0)
        app.clock.set(ten + 7 * hour)
        #expect(await app.coordinator.studyDay() == day)
        app.clock.set(ten + 13 * hour)
        #expect(await app.coordinator.studyDay().lowerBound == day.upperBound)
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

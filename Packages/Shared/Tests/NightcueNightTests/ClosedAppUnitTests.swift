import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
import Synchronization
import Testing

// Task 12d. What the acceptance tests don't reach: a memory that is slow, and the order of its writes.

private let sigA = SignatureID(rawValue: "sig-01")
private let ceiling = DBFS(value: -40)
private let ten = Date(timeIntervalSince1970: 1_749_592_800)  // 2025-06-10, 22:00 UTC
private let hour = 3_600.0

/// A night that an earlier start of the app left open.
private let leftOpen = SleepStart(night: ten - 4 * hour, start: ten, openNight: ten)

/// Holds calls until the test lets them go on, from the moment it is armed.
private actor Hold {
    private var isArmed = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    var count: Int { waiting.count }
    func arm() { isArmed = true }
    func pass() async {
        if isArmed { await withCheckedContinuation { waiting.append($0) } }
    }
    /// Lets go those that wait, and holds nobody after them.
    func open() {
        isArmed = false
        for waiter in waiting { waiter.resume() }
        waiting = []
    }
    /// Lets later calls pass, and goes on holding those that wait.
    func holdOnlyThese() { isArmed = false }
}

private final class Memory: Sendable {
    let sleep: Mutex<SleepStart?>
    let loads = Mutex(0)
    let saves = Mutex<[SleepStart]>([])
    let isFull = Mutex(false)
    let loading = Hold()
    let saving = Hold()

    init(_ sleep: SleepStart?) { self.sleep = Mutex(sleep) }

    func load() async -> SleepStart? {
        loads.withLock { $0 += 1 }
        await loading.pass()
        return sleep.withLock { $0 }
    }
    func save(_ new: SleepStart) async throws {
        await saving.pass()
        if isFull.withLock({ $0 }) { throw CocoaError(.fileWriteOutOfSpace) }
        saves.withLock { $0.append(new) }
        sleep.withLock { $0 = new }
    }
}

/// A start holds before its loop plays, so that a stop can overtake it. `isFailing` lets every start fail.
private final class SlowPlayer: StudySoundPlayer {
    let starting = Hold()
    let stopping = Hold()
    /// How many stops are done.
    let stops = Mutex(0)
    let isFailing = Mutex(false)
    private let isLooping = Mutex(false)
    var isPlaying: Bool { get async { isLooping.withLock { $0 } } }
    func start(signature: SignatureID, mode: ListeningMode) async throws {
        await starting.pass()
        // The loop before it is gone too.
        let isFailing = isFailing.withLock { $0 }
        isLooping.withLock { $0 = !isFailing }
        if isFailing { throw CocoaError(.featureUnsupported) }
    }
    func stop() async {
        await stopping.pass()
        isLooping.withLock { $0 = false }
        stops.withLock { $0 += 1 }
    }
}

private final class App: Sendable {
    let clock: FakeClock
    let engine = FakeNightAudioEngine()
    let player = FakeStudySoundPlayer()
    let memory: Memory
    let microphone = Mutex(true)
    let givenBack = Mutex(0)
    let lastEnd = Hold()
    let coordinator: NightCoordinator

    init(
        _ sleep: SleepStart? = nil, at time: Date = ten,
        studySound: (any StudySoundPlayer)? = nil
    ) {
        let clock = FakeClock(now: time)
        let memory = Memory(sleep)
        self.clock = clock
        self.memory = memory
        let box = Box()
        let lastEnd = lastEnd
        let begin = ContinuousClock.now
        coordinator = NightCoordinator(
            engine: engine, hearingCheck: FakeHearingCheck(levelWhenHeard: ceiling, engine: engine),
            studySound: studySound ?? player,
            microphoneIsAllowed: { box.app?.microphone.withLock { $0 } ?? false },
            studyData: StudyData(
                settle: {}, usableSessions: { _, _ in [] }, subjects: FakeSubjectStore(),
                nights: FakeNightLogStore()),
            planner: FakeNightPlanner(
                plan: NightPlan(
                    night: ten - 4 * hour, cued: [], uncuedControl: nil, isAdaptationNight: false,
                    controlSignature: sigA, cueWindow: 900...10_800, cueInterval: 10,
                    maxCueTime: 1_800, ceiling: ceiling)),
            maxCueTime: { 1_800 }, clock: clock,
            sleepMemory: SleepMemory(
                load: { await memory.load() }, save: { try await memory.save($0) }),
            sleepSignal: FakeSleepSignalSource(script: []),
            makeController: { FakeCueController(plan: $0) },
            calendar: {
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = .gmt
                return calendar
            },
            // Only the test moves the time, so that a slow machine can't make the memory late.
            now: { begin + .seconds(clock.now.timeIntervalSince(time)) },
            wait: { _ in
                await lastEnd.pass()
                try Task.checkCancellation()
            },
            extraTime: { { box.app?.givenBack.withLock { $0 += 1 } } })
        box.set(self)
    }

    /// The coordinator is made before the rest is.
    private final class Box: Sendable {
        private struct State { weak var app: App? }
        private let state = Mutex(State())
        var app: App? { state.withLock { $0.app } }
        func set(_ app: App) { state.withLock { $0.app = app } }
    }

    func openStartNight() async throws {
        try await coordinator.prepare()
        try await coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
        _ = try await coordinator.hearingCheck.heard()
    }

    func start() async throws {
        await lastEnd.arm()
        try await openStartNight()
        try await coordinator.startNight(noiseLevel: DBFS(value: -50))
    }

    /// Whether the study sound may start.
    func study() async -> Bool {
        let isAllowed =
            (try? await coordinator.studySound.start(signature: sigA, mode: .alone)) != nil
        #expect((player.playing != nil) == isAllowed)
        await coordinator.studySound.stop()
        return isAllowed
    }
}

private func waitUntil(_ isTrue: () async -> Bool) async throws {
    while !(await isTrue()) {
        try Task.checkCancellation()
        await Task.yield()
    }
}

@Suite(.timeLimit(.minutes(1))) struct ClosedAppUnitTests {
    /// Making a coordinator reads nothing. Once it is clear that no night is open, nobody asks again.
    @Test func theMemoryIsAskedOnce() async {
        let app = App()
        #expect(app.memory.loads.withLock { $0 } == 0)
        #expect(await app.study())
        #expect(await app.study())
        #expect(app.memory.loads.withLock { $0 } == 1)
    }

    /// The tracker waits for its start, and Start Night for the tracker. So the start has to be refused at once.
    @Test func aMemoryThatHangsHoldsUpNoNight() async throws {
        let app = App(leftOpen, at: ten + 4 * hour)
        await app.memory.loading.arm()
        let studying = Task { await app.study() }
        try await waitUntil { await app.memory.loading.count == 1 }
        // Only this read hangs.
        await app.memory.loading.holdOnlyThese()
        try await app.coordinator.prepare()
        #expect(await !studying.value)
        await app.coordinator.leave()
        try await app.start()
        await app.coordinator.endNight()
        #expect(app.player.calls.allSatisfy { if case .start = $0 { false } else { true } })
        await app.memory.loading.open()
    }

    @Test func aMemoryThatHangsHoldsUpNoClosing() async throws {
        let app = App(leftOpen, at: ten + 4 * hour)
        await app.memory.loading.arm()
        let studying = Task { await app.study() }
        try await waitUntil { await app.memory.loading.count == 1 }
        await app.coordinator.close()
        #expect(await !studying.value)
        #expect(app.player.calls.allSatisfy { if case .start = $0 { false } else { true } })
        await app.memory.loading.open()
    }

    /// Or the loop would begin after the session's end.
    @Test func stoppingRefusesAStartThatWaits() async throws {
        let app = App()
        await app.memory.loading.arm()
        let studying = Task {
            try await app.coordinator.studySound.start(signature: sigA, mode: .alone)
        }
        try await waitUntil { await app.memory.loading.count == 1 }
        await app.coordinator.studySound.stop()
        await #expect(throws: NightCoordinatorError.studySoundNotAllowed) {
            try await studying.value
        }
        await app.memory.loading.open()
        #expect(app.player.calls.allSatisfy { if case .start = $0 { false } else { true } })
        #expect(await app.study())
    }

    /// The start is on its way to the player, and the stop gets there first.
    @Test func aStopThatOvertakesTheStartCounts() async throws {
        let player = SlowPlayer()
        let app = App(studySound: player)
        let sound = app.coordinator.studySound
        await player.starting.arm()
        let first = Task { try await sound.start(signature: sigA, mode: .alone) }
        try await waitUntil { await player.starting.count == 1 }
        await sound.stop()
        await player.starting.open()
        await #expect(throws: NightCoordinatorError.studySoundNotAllowed) { try await first.value }
        #expect(await !player.isPlaying)

        // A later start isn't stopped by the one that was refused.
        await player.starting.arm()
        let second = Task { try await sound.start(signature: sigA, mode: .alone) }
        try await waitUntil { await player.starting.count == 1 }
        await sound.stop()
        await player.starting.holdOnlyThese()
        try await sound.start(signature: sigA, mode: .alone)
        await player.starting.open()
        await #expect(throws: NightCoordinatorError.studySoundNotAllowed) { try await second.value }
        #expect(await player.isPlaying)
        await sound.stop()
    }

    /// The first start was stopped, a second one plays, and a third one fails and ends that loop: nothing is wanted.
    @Test func aLateStartIsSilentAfterALoopThatAFailureEnded() async throws {
        let player = SlowPlayer()
        let sound = App(studySound: player).coordinator.studySound
        await player.starting.arm()
        let late = Task { try await sound.start(signature: sigA, mode: .alone) }
        try await waitUntil { await player.starting.count == 1 }
        await sound.stop()
        await player.starting.holdOnlyThese()
        try await sound.start(signature: sigA, mode: .alone)
        player.isFailing.withLock { $0 = true }
        await #expect(throws: CocoaError.self) {
            try await sound.start(signature: sigA, mode: .alone)
        }
        player.isFailing.withLock { $0 = false }
        await player.starting.open()
        await #expect(throws: NightCoordinatorError.studySoundNotAllowed) { try await late.value }
        #expect(await !player.isPlaying)
    }

    /// Everything is being deleted while a start waits: it isn't let through, not even for a moment.
    @Test func closingLetsNoStartThrough() async throws {
        for _ in 0..<300 {
            let app = App(leftOpen, at: ten + 4 * hour)
            await app.memory.loading.arm()
            let studying = Task(priority: .high) { await app.study() }
            try await waitUntil { await app.memory.loading.count == 1 }
            await app.coordinator.close()
            _ = await studying.value
            #expect(app.player.calls.allSatisfy { if case .start = $0 { false } else { true } })
            await app.memory.loading.open()
        }
    }

    /// An end in a new app has to read which sleep it ends. That read never answers.
    @Test(arguments: [0, 1, 2]) func anEndThatHangsHoldsUpNothing(_ way: Int) async throws {
        let app = App(leftOpen, at: ten + 9 * hour)
        await app.memory.loading.arm()
        switch way {
        case 0: await app.coordinator.endNight()
        case 1: await app.coordinator.leave()
        default: await app.coordinator.appWasOpened()
        }
        #expect(await app.memory.loading.count == 1)
        #expect(await app.study())
        // Only this one hangs.
        await app.memory.loading.holdOnlyThese()

        app.clock.set(ten + 24 * hour)
        try await app.start()
        #expect(app.memory.sleep.withLock { $0?.openNight } == ten + 24 * hour)
        // An answer that comes now is of no use to anyone.
        await app.memory.loading.open()
        try await Task.sleep(for: .milliseconds(20))
        #expect(app.memory.sleep.withLock { $0?.openNight } == ten + 24 * hour)
        await app.coordinator.endNight()
        #expect(app.givenBack.withLock { $0 } == 1)
        #expect(app.memory.sleep.withLock { $0 != nil && $0?.openNight == nil })
    }

    /// The night begins while the end is still being waited for.
    @Test func aNightGivesUpAnEndThatHangs() async throws {
        let app = App(leftOpen, at: ten + 9 * hour)
        await app.memory.loading.arm()
        let ending = Task { await app.coordinator.endNight() }
        try await waitUntil { await app.memory.loading.count == 1 }
        await app.memory.loading.holdOnlyThese()
        try await app.start()
        await ending.value
        #expect(await app.coordinator.isNightRunning)
        #expect(app.memory.sleep.withLock { $0?.openNight } == ten + 9 * hour)
        await app.coordinator.endNight()
        #expect(app.givenBack.withLock { $0 } == 1)
        await app.memory.loading.open()
    }

    /// Slower than anyone waits, but it answers: then the end is still remembered.
    @Test func aSlowEndIsStillRemembered() async throws {
        let app = App(leftOpen, at: ten + 9 * hour)
        await app.memory.loading.arm()
        await app.coordinator.endNight()
        #expect(app.memory.saves.withLock { $0.isEmpty })
        await app.memory.loading.open()
        try await waitUntil { app.memory.sleep.withLock { $0?.openNight == nil } }
        #expect(app.memory.sleep.withLock { $0?.start } == ten)
    }

    @Test func openingTheAppAnswersAStartThatWaits() async throws {
        let app = App(leftOpen, at: ten + 4 * hour)
        await app.memory.loading.arm()
        let studying = Task { await app.study() }
        try await waitUntil { await app.memory.loading.count == 1 }
        await app.coordinator.appWasOpened()
        #expect(await studying.value)
        // The late answer changes nothing.
        await app.memory.loading.open()
        try await Task.sleep(for: .milliseconds(20))
        #expect(await app.study())
    }

    /// The end is still being written when the next night begins.
    @Test func aLateEndLeavesTheNewNightOpen() async throws {
        let app = App()
        try await app.start()
        await app.memory.saving.arm()
        let ending = Task { await app.coordinator.endNight() }
        try await waitUntil { await app.memory.saving.count == 1 }
        // Only this write is slow: a later one that didn't wait for it would be overwritten.
        await app.memory.saving.holdOnlyThese()
        app.clock.advance(by: hour)
        let starting = Task { try await app.start() }
        try await waitUntil { await app.coordinator.isNightRunning }
        #expect(app.engine.isNoisePlaying, "the night doesn't wait for it")
        try await Task.sleep(for: .milliseconds(20))
        #expect(app.memory.saves.withLock { $0.count } == 1)
        await app.memory.saving.open()
        await ending.value
        try await starting.value
        #expect(app.memory.sleep.withLock { $0?.openNight } == ten + hour)
        #expect(app.memory.saves.withLock { $0.map(\.openNight) } == [ten, nil, ten + hour])
        await app.coordinator.endNight()
        #expect(app.memory.saves.withLock { $0.last?.openNight } == nil)
        #expect(app.memory.saves.withLock { $0.count } == 4)
    }

    /// The start is still being written when the night ends.
    @Test func anEndDuringItsStartIsWrittenAfterIt() async throws {
        let app = App()
        await app.memory.saving.arm()
        let starting = Task { try await app.start() }
        try await waitUntil { await app.memory.saving.count == 1 }
        let ending = Task { await app.coordinator.endNight() }
        try await waitUntil { !app.engine.isNoisePlaying }
        await app.memory.saving.open()
        try await starting.value
        await ending.value
        #expect(app.memory.saves.withLock { $0.map(\.openNight) } == [ten, nil])
    }

    /// By the user, and after 12 hours. The sound is off before it is written, and the time is needed until then.
    @Test(arguments: [false, true]) func theTimeLastsUntilTheEndIsWritten(_ byItself: Bool)
        async throws
    {
        let app = App()
        try await app.start()
        try await waitUntil { await app.lastEnd.count == 1 }
        await app.memory.saving.arm()
        let ending = Task {
            if byItself { await app.lastEnd.open() } else { await app.coordinator.endNight() }
        }
        try await waitUntil { await app.memory.saving.count == 1 }
        #expect(!app.engine.isNoisePlaying)
        try await Task.sleep(for: .milliseconds(20))
        #expect(app.givenBack.withLock { $0 } == 0)
        #expect(await app.study(), "the study sound doesn't wait for it")
        await app.memory.saving.open()
        await ending.value
        try await waitUntil { app.givenBack.withLock { $0 } == 1 }
        #expect(app.memory.sleep.withLock { $0 } != nil)
        #expect(app.memory.sleep.withLock { $0?.openNight } == nil)
        await app.lastEnd.open()
    }

    /// A phone that was full has room again.
    @Test func anotherEndTriesToRememberItAgain() async throws {
        let app = App()
        try await app.start()
        app.memory.isFull.withLock { $0 = true }
        await app.coordinator.endNight()
        #expect(app.memory.sleep.withLock { $0?.openNight } == ten)
        app.memory.isFull.withLock { $0 = false }
        await app.coordinator.endNight()
        #expect(app.memory.sleep.withLock { $0 != nil && $0?.openNight == nil })
        // And then there is nothing more to write.
        await app.coordinator.leave()
        #expect(app.memory.saves.withLock { $0.count } == 2)
    }

    /// The start couldn't be written, but its end can: then the sleep is remembered with it.
    @Test func anEndRemembersASleepThatWasNotWritten() async throws {
        let app = App()
        app.memory.isFull.withLock { $0 = true }
        try await app.start()
        app.memory.isFull.withLock { $0 = false }
        await app.coordinator.endNight()
        #expect(app.memory.sleep.withLock { $0?.start } == ten)
        #expect(app.memory.sleep.withLock { $0?.openNight } == nil)
    }

    @Test func withoutAnOpenNightNothingIsWritten() async throws {
        for sleep in [nil, SleepStart(night: ten - 4 * hour, start: ten)] {
            let app = App(sleep, at: ten + 9 * hour)
            await app.coordinator.endNight()
            await app.coordinator.leave()
            #expect(app.memory.saves.withLock { $0.isEmpty })
        }
    }

    /// The end has to read the memory first in a new app, and meanwhile everything is deleted.
    @Test func closingStopsAnEndThatStillReads() async throws {
        let app = App(leftOpen, at: ten + 9 * hour)
        await app.memory.loading.arm()
        let ending = Task { await app.coordinator.endNight() }
        try await waitUntil { await app.memory.loading.count == 1 }
        await app.coordinator.close()
        await ending.value
        // Nobody waits for the answer. When it comes, nothing is written.
        await app.memory.loading.open()
        try await Task.sleep(for: .milliseconds(20))
        #expect(app.memory.saves.withLock { $0.isEmpty })
    }

    /// Start Night ends the night and then can't open. This app knows that nobody sleeps beside it any more.
    @Test func anOwnNightThatWasReplacedKeepsNothingOff() async throws {
        let app = App()
        try await app.start()
        app.microphone.withLock { $0 = false }
        await #expect(throws: NightCoordinatorError.microphoneNotAllowed) {
            try await app.coordinator.prepare()
        }
        #expect(await app.study())
    }

    /// A Start Night that can't open says nothing about the night of an earlier app.
    @Test func aStartNightThatFailsStaysCareful() async throws {
        let app = App(leftOpen, at: ten + 4 * hour)
        app.microphone.withLock { $0 = false }
        try? await app.coordinator.prepare()
        #expect(await !app.study())
    }

    /// Task 12f. The player answered when Start Night opened, and hangs when the night begins. Nothing starts, Start
    /// Night stays open, and the check can be repeated.
    @Test func aNightWaitsForNoPlayerForEver() async throws {
        let player = SlowPlayer()
        let app = App(studySound: player)
        await app.lastEnd.arm()
        try await app.openStartNight()
        await player.stopping.arm()
        await #expect(throws: NightCoordinatorError.studySoundNotStopped) {
            try await app.coordinator.startNight(noiseLevel: DBFS(value: -50))
        }
        #expect(!app.engine.isNoisePlaying)
        #expect(!app.engine.calls.contains { if case .beginNight = $0 { true } else { false } })
        #expect(app.memory.saves.withLock { $0.isEmpty })

        await player.stopping.open()
        try await app.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
        _ = try await app.coordinator.hearingCheck.heard()
        try await app.coordinator.startNight(noiseLevel: DBFS(value: -50))
        #expect(app.engine.isNoisePlaying)
        await app.coordinator.endNight()
    }

    /// Start Night didn't open, so nobody has to leave it: the study sound works again once the player has answered.
    @Test func aStartNightThatGivesUpIsClosed() async throws {
        let player = SlowPlayer()
        let app = App(studySound: player)
        await player.stopping.arm()
        await #expect(throws: NightCoordinatorError.studySoundNotStopped) {
            try await app.coordinator.prepare()
        }
        await #expect(throws: NightCoordinatorError.hearingCheckNotAllowed) {
            try await app.coordinator.hearingCheck.begin(signature: sigA, source: .earbuds)
        }
        await player.stopping.open()
        // Or it could still end the next loop.
        try await waitUntil { player.stops.withLock { $0 } == 1 }
        try await app.coordinator.studySound.start(signature: sigA, mode: .alone)
        #expect(await player.isPlaying)
        await app.coordinator.studySound.stop()
    }

    /// The start of a session hangs. As long as it isn't answered, every try gives up.
    @Test func startNightWorksOnceTheOldStartIsAnswered() async throws {
        let player = SlowPlayer()
        let app = App(studySound: player)
        let sound = app.coordinator.studySound
        await player.starting.arm()
        let studying = Task { try await sound.start(signature: sigA, mode: .alone) }
        try await waitUntil { await player.starting.count == 1 }
        for _ in 0..<2 {
            await #expect(throws: NightCoordinatorError.studySoundNotStopped) {
                try await app.coordinator.prepare()
            }
        }
        await player.starting.open()
        await #expect(throws: NightCoordinatorError.studySoundNotAllowed) {
            try await studying.value
        }
        #expect(await !player.isPlaying)
        try await app.start()
        #expect(app.engine.isNoisePlaying)
        await app.coordinator.endNight()
    }

    @Test func aStartThatIsNoNumberKeepsItOff() async {
        var sleep = leftOpen
        sleep.openNight = Date(timeIntervalSinceReferenceDate: .nan)
        #expect(await !App(sleep, at: ten + 40 * hour).study())
    }
}

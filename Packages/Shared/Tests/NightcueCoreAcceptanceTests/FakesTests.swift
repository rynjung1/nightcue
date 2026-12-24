import Foundation
import NightcueCore
import NightcueTestSupport
import Testing

// Task 3. Each fake follows docs/CONTRACTS.md, can be scripted, and records its calls.

private let start = Date(timeIntervalSince1970: 1_700_000_000)
private let signature = SignatureID(rawValue: "sig-01")
private struct Boom: Error, Equatable {}

private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }
private func level(_ value: Double) -> DBFS { DBFS(value: value) }

private func makePlan(ceiling: Double = -40) -> NightPlan {
    NightPlan(
        night: start, cued: [SubjectWeight(subjectID: UUID(), signatureID: signature, weight: 1)],
        uncuedControl: nil, isAdaptationNight: false,
        controlSignature: SignatureID(rawValue: "sig-control"), cueWindow: 900...10_800,
        cueInterval: 10, maxCueTime: 1_800, ceiling: level(ceiling))
}

private func makeSummary(night: Date, stops: [StopReason] = []) -> NightSummary {
    var plan = makePlan()
    plan.night = night
    return NightSummary(
        plan: plan, lightsOut: night, sleepOnset: nil, cues: [], stops: stops, healthStages: [])
}

private func estimate(_ seconds: TimeInterval, stirring: Bool = false) -> SleepEstimate {
    SleepEstimate(
        time: at(seconds), sleepOnset: start, pDeep: 1, stirring: stirring, signalOK: true)
}

@Test func clockMovesOnlyWhenTold() {
    let clock = FakeClock(now: start)
    #expect(clock.now == start)
    clock.advance(by: 90)
    #expect(clock.now == at(90))
    clock.set(start)
    #expect(clock.now == start)
}

// MARK: Stores

@Test func subjectStoreReplacesDeletesAndRecords() async throws {
    let store = FakeSubjectStore()
    var subject = Subject(
        id: UUID(), name: "A", signatureID: signature, studyApps: [], schedule: [])
    try await store.save(subject)
    subject.name = "B"
    try await store.save(subject)
    #expect(try await store.all() == [subject])
    try await store.delete(UUID())
    try await store.delete(subject.id)
    #expect(try await store.all() == [])
    #expect(store.calls.count == 6)
    guard case .delete(subject.id) = store.calls[4] else {
        Issue.record("call 5 was \(store.calls[4])")
        return
    }
}

@Test func sessionStoreFollowsTheContract() async throws {
    let store = FakeStudySessionStore()
    let late = try await store.begin(app: .paper, mode: .alone, at: at(100))
    let early = try await store.begin(app: .quizlet, mode: .overMusic, at: at(0))
    #expect(early.end == nil)
    #expect(try await store.sessions(from: at(0), to: at(100)).map(\.id) == [early.id])
    #expect(try await store.sessions(from: at(0), to: at(101)).map(\.id) == [early.id, late.id])

    let subject = UUID()
    try await store.assign(subject: subject, to: late.id, confirmed: true)
    try await store.finish(late.id, at: at(200), confirmed: true)
    try await store.finish(late.id, at: at(150), confirmed: true)
    let stored = try await store.sessions(from: at(100), to: at(101)).first
    #expect(stored?.end == at(150))
    #expect(stored?.subjectID == subject)
    #expect(stored?.subjectConfirmed == true)

    await #expect(throws: StoreError.endBeforeStart) {
        try await store.finish(late.id, at: at(99), confirmed: true)
    }
    // Comparing dates with >= lets this through: an end that is no number is not after the start.
    await #expect(throws: StoreError.endBeforeStart) {
        try await store.finish(late.id, at: at(.nan), confirmed: true)
    }
    #expect(try await store.sessions(from: at(100), to: at(101)).first?.end == at(150))
    await #expect(throws: StoreError.notFound) {
        try await store.finish(UUID(), at: at(1), confirmed: true)
    }
    await #expect(throws: StoreError.notFound) {
        try await store.assign(subject: subject, to: UUID(), confirmed: false)
    }
    try await store.deleteAll()
    #expect(try await store.sessions(from: .distantPast, to: .distantFuture) == [])
}

// Task 22, CCR-12.
@Test func aSessionKnowsWhetherItsEndIsConfirmed() async throws {
    let store = FakeStudySessionStore()
    let id = try await store.begin(app: .paper, mode: .alone, at: at(100)).id
    func stored() async throws -> StudySession? {
        try await store.sessions(from: at(0), to: at(1_000)).first
    }
    #expect(try await stored()?.endConfirmed == false)
    try await store.finish(id, at: at(200), confirmed: false)
    #expect(try await stored()?.endConfirmed == false)
    // Confirming the subject says nothing about the end.
    try await store.assign(subject: UUID(), to: id, confirmed: true)
    #expect(try await stored()?.endConfirmed == false)
    try await store.finish(id, at: at(150), confirmed: true)
    #expect(try await stored()?.endConfirmed == true)
    try await store.assign(subject: UUID(), to: id, confirmed: false)
    #expect(try await stored()?.endConfirmed == true)

    await #expect(throws: StoreError.endBeforeStart) {
        try await store.finish(id, at: at(99), confirmed: false)
    }
    #expect(try await stored()?.end == at(150))
    #expect(try await stored()?.endConfirmed == true)
    try await store.finish(id, at: at(180), confirmed: false)
    #expect(try await stored()?.endConfirmed == false)
    #expect(store.calls.contains(.finish(id, at: at(180), confirmed: false)))
}

@Test func aNewSessionValueHasNoConfirmedEnd() {
    let session = StudySession(
        id: UUID(), app: .paper, subjectID: nil, subjectConfirmed: true, mode: .alone, start: start,
        end: at(60))
    #expect(!session.endConfirmed)
}

// Task 22, CCR-11.
@Test func theStudyPlayerSaysWhetherItPlays() async throws {
    let player = FakeStudySoundPlayer()
    #expect(await !player.isPlaying)
    try await player.start(signature: signature, mode: .alone)
    #expect(await player.isPlaying)
    player.stopByItself()
    #expect(await !player.isPlaying)
    #expect(player.playing == nil)
    // Nobody called it, so it isn't a call.
    #expect(player.calls == [.start(signature: signature, mode: .alone)])

    try await player.start(signature: signature, mode: .alone)
    await player.stop()
    #expect(await !player.isPlaying)

    player.failNext(with: Boom())
    await #expect(throws: Boom()) { try await player.start(signature: signature, mode: .alone) }
    #expect(await !player.isPlaying)

    // A start that throws while a loop plays leaves nothing playing.
    try await player.start(signature: signature, mode: .alone)
    player.failNext(with: Boom())
    await #expect(throws: Boom()) { try await player.start(signature: signature, mode: .alone) }
    #expect(await !player.isPlaying)
}

// Task 23, CCR-13.
@Test func theStudyLoopCanComeBackInOtherHeadphones() async throws {
    let player = FakeStudySoundPlayer()
    try await player.start(signature: signature, mode: .alone)
    player.switchHeadphones()
    #expect(player.playing == nil)
    #expect(await !player.isPlaying)
    player.resumeInOtherHeadphones()
    #expect(player.playing == signature)
    #expect(await player.isPlaying)
    #expect(player.calls == [.start(signature: signature, mode: .alone)])

    // Nothing waits any more, so a second resume after a stop does nothing.
    await player.stop()
    player.resumeInOtherHeadphones()
    #expect(player.playing == nil)
}

@Test func theWaitForOtherHeadphonesEndsForGood() async throws {
    let player = FakeStudySoundPlayer()
    let other = SignatureID(rawValue: "sig-other")
    player.switchHeadphones()
    player.resumeInOtherHeadphones()
    #expect(player.playing == nil, "nothing had played")

    try await player.start(signature: signature, mode: .alone)
    player.switchHeadphones()
    await player.stop()
    player.resumeInOtherHeadphones()
    #expect(player.playing == nil, "after stop")

    try await player.start(signature: signature, mode: .alone)
    player.switchHeadphones()
    player.stopByItself()
    player.resumeInOtherHeadphones()
    #expect(player.playing == nil, "after a call, or without headphones")

    try await player.start(signature: signature, mode: .alone)
    player.switchHeadphones()
    try await player.start(signature: other, mode: .alone)
    player.resumeInOtherHeadphones()
    #expect(player.playing == other, "after a new start")

    player.switchHeadphones()
    player.failNext(with: Boom())
    await #expect(throws: Boom()) { try await player.start(signature: signature, mode: .alone) }
    player.resumeInOtherHeadphones()
    #expect(player.playing == nil, "after a start that threw")
}

@Test func sessionsWithTheSameStartKeepTheirOrder() async throws {
    let store = FakeStudySessionStore()
    var ids: [UUID] = []
    for _ in 0..<20 {
        ids.append(try await store.begin(app: .paper, mode: .alone, at: start).id)
    }
    #expect(try await store.sessions(from: start, to: at(1)).map(\.id) == ids)
}

@Test func subjectsDoNotComeBackInTheOrderTheyWereSaved() async throws {
    // The contract promises no order, so the fake exposes callers that forget to sort.
    let subjects = ["A", "B", "C"].map {
        Subject(id: UUID(), name: $0, signatureID: signature, studyApps: [], schedule: [])
    }
    let store = FakeSubjectStore()
    for subject in subjects { try await store.save(subject) }
    let all = try await store.all()
    #expect(Set(all) == Set(subjects))
    #expect(all != subjects)
}

@Test func nightStoreKeepsTheLatestOldestFirst() async throws {
    let store = FakeNightLogStore()
    for day in [2.0, 1, 3] { try await store.save(makeSummary(night: at(day * 86_400))) }
    try await store.save(makeSummary(night: at(3 * 86_400), stops: [.userEnded]))
    let latest = try await store.nights(last: 2)
    #expect(latest.map(\.plan.night) == [at(2 * 86_400), at(3 * 86_400)])
    #expect(latest.last?.stops == [.userEnded])
    #expect(try await store.nights(last: 10).count == 3)
    #expect(try await store.nights(last: 0).isEmpty)
    #expect(try await store.nights(last: -1).isEmpty)
    try await store.deleteAll()
    #expect(try await store.nights(last: 10).isEmpty)
}

@Test func selfCheckStoreReplacesTheSameDay() async throws {
    let store = FakeSelfCheckStore()
    let subject = UUID()
    try await store.save(SelfCheckScore(subjectID: subject, date: at(86_400), score: 0.9))
    try await store.save(SelfCheckScore(subjectID: subject, date: start, score: 0.2))
    try await store.save(SelfCheckScore(subjectID: subject, date: start, score: 0.6))
    #expect(try await store.scores(from: start, to: at(86_400)).map(\.score) == [0.6])
    #expect(try await store.scores(from: start, to: at(86_401)).map(\.score) == [0.6, 0.9])
    try await store.deleteAll()
    #expect(try await store.scores(from: .distantPast, to: .distantFuture).isEmpty)
}

@Test func failNextFailsExactlyOneCall() async throws {
    let store = FakeSubjectStore()
    store.failNext(with: Boom())
    await #expect(throws: Boom.self) { try await store.all() }
    #expect(try await store.all().isEmpty)

    let engine = FakeNightAudioEngine()
    engine.failNext(with: Boom())
    await #expect(throws: Boom.self) {
        try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
    }
    await #expect(throws: NightAudioError.notRunning) {
        try await engine.play(signature: signature, level: level(-50))
    }

    let hearing = FakeHearingCheck(levelWhenHeard: level(-55))
    try await hearing.begin(signature: signature, source: .earbuds)
    hearing.failNext(with: Boom())
    await #expect(throws: Boom.self) {
        try await hearing.begin(signature: signature, source: .earbuds)
    }
    await #expect(throws: HearingCheckError.notRunning) { try await hearing.heard() }
}

// MARK: Audio

@Test func studyPlayerShowsWhatIsPlaying() async throws {
    let player = FakeStudySoundPlayer()
    #expect(player.playing == nil)
    try await player.start(signature: signature, mode: .overMusic)
    #expect(player.playing == signature)
    await player.stop()
    #expect(player.playing == nil)
    #expect(player.calls.count == 2)
}

@Test func engineClampsAndOnlyLowersItsCeiling() async throws {
    let engine = FakeNightAudioEngine()
    try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
    try await engine.play(signature: signature, level: level(-10))
    #expect(engine.soundingLevel == level(-40))
    #expect(try await engine.lowerCeiling(byDecibels: 6) == level(-46))
    #expect(engine.soundingLevel == level(-46), "a sounding cue must drop at once")
    try await engine.play(signature: signature, level: level(-10))
    try await engine.play(signature: signature, level: level(-60))
    #expect(engine.played.map(\.level) == [level(-40), level(-46), level(-60)])

    for bad in [-1, Double.nan, .infinity, -Double.infinity] {
        await #expect(throws: NightAudioError.invalidCeilingReduction) {
            try await engine.lowerCeiling(byDecibels: bad)
        }
    }
    await #expect(throws: NightAudioError.alreadyRunning) {
        try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(1))
    }
    #expect(engine.ceiling == level(-46))
    #expect(try await engine.lowerCeiling(byDecibels: 500) == level(-160))
    await engine.stopCues()
    #expect(engine.soundingLevel == nil)
    await engine.endNight()
    #expect(engine.ceiling == nil)
}

@Test func theFakesNoiseIsLimitedAndNeverComesBackByItself() async throws {
    let engine = FakeNightAudioEngine()
    #expect(engine.noiseLevel == nil)
    for (asked, expected) in [(-50.0, -50.0), (-30, -30), (-10, -30), (0, -30)] {
        try await engine.beginNight(
            source: .earbuds, noiseLevel: level(asked), ceiling: level(-40))
        #expect(engine.noiseLevel == level(expected))
        await engine.endNight()
        #expect(engine.noiseLevel == nil)
    }
    try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
    engine.send(.interruptionBegan)
    #expect(engine.noiseLevel == nil)
    engine.send(.interruptionEnded)
    #expect(engine.noiseLevel == nil)
    try await engine.play(signature: SignatureID(rawValue: "sig-01"), level: level(-45))
    #expect(engine.noiseLevel == nil)
}

@Test func theFakesCueEndsAfterFiveSeconds() async throws {
    let engine = FakeNightAudioEngine()
    let signature = SignatureID(rawValue: "sig-01")
    try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
    try await engine.play(signature: signature, level: level(-45))
    engine.passAudioTime(4)
    #expect(engine.sounding != nil)
    // A new cue has its own five seconds.
    try await engine.play(signature: signature, level: level(-45))
    engine.passAudioTime(4)
    #expect(engine.sounding != nil)
    engine.passAudioTime(1)
    #expect(engine.sounding == nil)
    #expect(engine.noiseLevel == level(-50))
    engine.passAudioTime(60)
    #expect(engine.sounding == nil)
}

@Test func theFakeStartsNoNightWithoutTheMicrophone() async throws {
    let engine = FakeNightAudioEngine()
    engine.denyMicrophone()
    await #expect(throws: FakeNightAudioEngine.MicrophoneDenied.self) {
        try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
    }
    #expect(engine.noiseLevel == nil)
    await #expect(throws: NightAudioError.notRunning) {
        try await engine.play(signature: SignatureID(rawValue: "sig-01"), level: level(-45))
    }
}

@Test func engineRefusesBadLevelsAndBadTiming() async throws {
    let engine = FakeNightAudioEngine()
    await #expect(throws: NightAudioError.notRunning) {
        try await engine.play(signature: signature, level: level(.nan))
    }
    await #expect(throws: NightAudioError.notRunning) {
        try await engine.lowerCeiling(byDecibels: -1)
    }
    for bad in [0.5, Double.nan, .infinity, -Double.infinity] {
        await #expect(throws: NightAudioError.invalidLevel) {
            try await engine.beginNight(
                source: .earbuds, noiseLevel: level(-50), ceiling: level(bad))
        }
        await #expect(throws: NightAudioError.invalidLevel) {
            try await engine.beginNight(
                source: .earbuds, noiseLevel: level(bad), ceiling: level(-40))
        }
    }
    try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-200))
    #expect(engine.ceiling == level(-160))
    for bad in [0.5, Double.nan, .infinity, -Double.infinity] {
        await #expect(throws: NightAudioError.invalidLevel) {
            try await engine.play(signature: signature, level: level(bad))
        }
    }
    #expect(engine.played.isEmpty)
}

@Test func routeChangeBlocksCuesForTheNightAndInterruptionUntilItEnds() async throws {
    let engine = FakeNightAudioEngine()
    try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
    try await engine.play(signature: signature, level: level(-45))
    engine.send(.interruptionBegan)
    #expect(engine.soundingLevel == nil)
    await #expect(throws: NightAudioError.cuesBlocked) {
        try await engine.play(signature: signature, level: level(.nan))
    }
    engine.send(.interruptionEnded)
    try await engine.play(signature: signature, level: level(-45))
    engine.send(.routeChanged)
    #expect(engine.soundingLevel == nil)
    engine.send(.interruptionBegan)
    engine.send(.interruptionEnded)
    await #expect(throws: NightAudioError.cuesBlocked) {
        try await engine.play(signature: signature, level: level(-45))
    }
    #expect(try await engine.lowerCeiling(byDecibels: 3) == level(-43))
    await engine.endNight()
    let hearing = FakeHearingCheck(levelWhenHeard: level(-40), engine: engine)
    try await hearing.begin(signature: signature, source: .earbuds)
    _ = try await hearing.heard()
    try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
    try await engine.play(signature: signature, level: level(-45))
    #expect(engine.played.count == 3)
}

@Test func aRouteChangeSinceTheHearingCheckRefusesTheNight() async throws {
    let engine = FakeNightAudioEngine()
    let hearing = FakeHearingCheck(levelWhenHeard: level(-40), engine: engine)
    try await hearing.begin(signature: signature, source: .earbuds)
    let ceiling = try await hearing.heard()
    engine.send(.routeChanged)
    for attempt in [ceiling, ceiling, level(.nan)] {
        await #expect(throws: NightAudioError.hearingCheckNeeded) {
            try await engine.beginNight(
                source: .earbuds, noiseLevel: level(-50), ceiling: attempt)
        }
    }
    // Starting or cancelling a check is not enough; only a heard level counts.
    try await hearing.begin(signature: signature, source: .earbuds)
    await hearing.cancel()
    await #expect(throws: NightAudioError.hearingCheckNeeded) {
        try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: ceiling)
    }
    #expect(engine.ceiling == nil)
    try await hearing.begin(signature: signature, source: .earbuds)
    _ = try await hearing.heard()
    try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: ceiling)
    await #expect(throws: NightAudioError.alreadyRunning) {
        engine.send(.routeChanged)
        try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: ceiling)
    }
}

@Test func aRouteChangeOrInterruptionCancelsARunningHearingCheck() async throws {
    for event in [AudioEvent.routeChanged, .interruptionBegan] {
        let engine = FakeNightAudioEngine()
        let hearing = FakeHearingCheck(levelWhenHeard: level(-40), engine: engine)
        try await hearing.begin(signature: signature, source: .earbuds)
        engine.send(event)
        engine.send(.interruptionEnded)
        await #expect(throws: HearingCheckError.notRunning) { try await hearing.heard() }
        try await hearing.begin(signature: signature, source: .earbuds)
        #expect(try await hearing.heard() == level(-40))
    }
}

@Test func engineStreamsAreIndependentAndFinishAtEndNight() async throws {
    let engine = FakeNightAudioEngine()
    let first = engine.events()
    let second = engine.events()
    let mic = engine.micLevels()
    await #expect(throws: NightAudioError.invalidLevel) {
        try await engine.beginNight(source: .earbuds, noiseLevel: level(1), ceiling: level(-40))
    }
    try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
    engine.send(.interruptionBegan)
    let late = engine.events()
    engine.send(.interruptionEnded)
    engine.send(MicLevelSample(time: start, rms: level(-70), cuePlaying: false))
    await engine.endNight()

    var seen: [[AudioEvent]] = []
    for stream in [first, second, late] {
        var events: [AudioEvent] = []
        for await event in stream { events.append(event) }
        seen.append(events)
    }
    #expect(
        seen == [
            [.interruptionBegan, .interruptionEnded], [.interruptionBegan, .interruptionEnded],
            [.interruptionEnded],
        ])
    var levels: [DBFS] = []
    for await sample in mic { levels.append(sample.rms) }
    #expect(levels == [level(-70)])

    let unused = engine.events()
    await engine.endNight()
    for await event in unused { Issue.record("unexpected \(event)") }
}

@Test func hearingCheckGivesALevelOncePerCheck() async throws {
    let hearing = FakeHearingCheck(levelWhenHeard: level(-55))
    await #expect(throws: HearingCheckError.notRunning) { try await hearing.heard() }
    try await hearing.begin(signature: signature, source: .speaker(distanceMeters: 1))
    #expect(try await hearing.heard() == level(-55))
    await #expect(throws: HearingCheckError.notRunning) { try await hearing.heard() }
    try await hearing.begin(signature: signature, source: .earbuds)
    await hearing.cancel()
    await #expect(throws: HearingCheckError.notRunning) { try await hearing.heard() }
}

// MARK: Sensing and policy

@Test func signalSourceRunsAScriptOrFollowsTheMic() async {
    let empty = AsyncStream<MicLevelSample> { $0.finish() }
    let scripted = FakeSleepSignalSource(script: [estimate(1), estimate(2)])
    var times: [Date] = []
    for await e in scripted.estimates(mic: empty, lightsOut: start) { times.append(e.time) }
    #expect(times == [at(1), at(2)])

    let mic = AsyncStream<MicLevelSample> { stream in
        for i in 1...3 {
            stream.yield(MicLevelSample(time: at(Double(i)), rms: level(-60), cuePlaying: i == 2))
        }
        stream.finish()
    }
    let following = FakeSleepSignalSource { sample in
        sample.cuePlaying
            ? nil
            : SleepEstimate(
                time: sample.time, sleepOnset: nil, pDeep: 0, stirring: false, signalOK: true)
    }
    times = []
    for await e in following.estimates(mic: mic, lightsOut: start) { times.append(e.time) }
    #expect(times == [at(1), at(3)])
}

@Test func historyReturnsOverlappingStagesUncut() async throws {
    let stages = [(30.0, 40.0), (0, 10), (20, 30), (10, 20)].map {
        SleepStageInterval(start: at($0.0), end: at($0.1), stage: .deep)
    }
    let provider = FakeSleepHistoryProvider(stages: stages)
    let found = try await provider.stages(from: at(10), to: at(25))
    #expect(found.map(\.start) == [at(10), at(20)])
    #expect(found.last?.end == at(30))
}

@Test func plannerReturnsItsPlanWithTonightsCeiling() {
    let planner = FakeNightPlanner(plan: makePlan(ceiling: -20))
    let plan = planner.plan(
        night: at(86_400), sessions: [], subjects: [], history: [], ceiling: level(-48))
    #expect(plan.ceiling == level(-48))
    #expect(plan.night == at(86_400))
    #expect(plan.cued.count == 1)
    #expect(planner.calls.count == 1)
}

@Test func scriptedControllerReturnsItsScriptThenNothing() {
    var controller = FakeCueController(script: [[.lowerCeiling(byDecibels: 3)], []])
    #expect(controller.handle(estimate(1)) == [.lowerCeiling(byDecibels: 3)])
    #expect(controller.handle(.routeChanged) == [])
    #expect(controller.handle(estimate(2)) == [])
}

@Test func plannedControllerObeysTheInvariants() {
    var controller = FakeCueController(plan: makePlan())
    #expect(controller.handle(estimate(899)) == [])
    #expect(controller.handle(estimate(900)) == [.play(signature, level: level(-40))])
    #expect(controller.handle(estimate(905)) == [])
    #expect(controller.handle(estimate(910)) == [.play(signature, level: level(-40))])
    #expect(controller.handle(estimate(920, stirring: true)).contains(.stopCues(.stirring)))
    #expect(controller.handle(.interruptionBegan).contains(.stopCues(.interrupted)))
    #expect(controller.handle(.routeChanged).contains(.stopCues(.routeChanged)))
    #expect(controller.handle(estimate(2_000)) == [])
}

@Test func plannedControllerStaysSilentAfterARouteChangeAlone() {
    var controller = FakeCueController(plan: makePlan())
    #expect(controller.handle(.routeChanged) == [.stopCues(.routeChanged)])
    #expect(controller.handle(estimate(2_000)) == [])
}

// Task 21. A rising check takes its time from the test, so a machine that stalls can't break it.
@Test func aRisingCheckFollowsTheTimeItIsGiven() async throws {
    let start = ContinuousClock.now
    let time = FakeTime(start)
    let hearing = FakeHearingCheck(risingBy: 4, now: { time.now })
    let signature = SignatureID(rawValue: "sig-01")
    try await hearing.begin(signature: signature, source: .earbuds)

    #expect(hearing.sounding?.level == DBFS(value: -80))
    time.now = start + .seconds(5)
    #expect(hearing.sounding?.level == DBFS(value: -60))
    // The top after 15 s, and the end 5 s later.
    time.now = start + .seconds(15)
    #expect(hearing.sounding?.level == DBFS(value: -20))
    time.now = start + .seconds(19.5)
    #expect(hearing.sounding?.level == DBFS(value: -20))
    time.now = start + .seconds(20.5)
    #expect(hearing.sounding == nil)
    await #expect(throws: HearingCheckError.notRunning) { try await hearing.heard() }

    // A new check counts from its own beginning.
    try await hearing.begin(signature: signature, source: .earbuds)
    time.now = start + .seconds(25.5)
    #expect(try await hearing.heard() == DBFS(value: -60))
}

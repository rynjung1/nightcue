import Foundation
import NightcueCore
import NightcueTestSupport
import Testing

// Contract rules that FakesTests.swift, the manager's acceptance test, does not reach.

private struct Boom: Error {}
private let start = Date(timeIntervalSince1970: 1_700_000_000)
private let sigA = SignatureID(rawValue: "sig-a")
private let sigB = SignatureID(rawValue: "sig-b")
private let control = SignatureID(rawValue: "sig-control")

private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }
private func level(_ value: Double) -> DBFS { DBFS(value: value) }

private func makePlan(adaptation: Bool = false, ceiling: Double = -40) -> NightPlan {
    NightPlan(
        night: start,
        cued: [
            SubjectWeight(subjectID: UUID(), signatureID: sigA, weight: 0.75),
            SubjectWeight(subjectID: UUID(), signatureID: sigB, weight: 0.25),
        ],
        uncuedControl: nil, isAdaptationNight: adaptation, controlSignature: control,
        cueWindow: 900...10_800, cueInterval: 10, maxCueTime: 1_800, ceiling: level(ceiling))
}

private func estimate(
    _ seconds: TimeInterval, onset: Date? = start, stirring: Bool = false, signalOK: Bool = true
) -> SleepEstimate {
    SleepEstimate(
        time: at(seconds), sleepOnset: onset, pDeep: 1, stirring: stirring, signalOK: signalOK)
}

/// Runs a whole night at one estimate per second and returns the signatures played.
private func signaturesPlayed(_ plan: NightPlan) -> [SignatureID] {
    var controller = FakeCueController(plan: plan)
    return (0...12_000).flatMap { controller.handle(estimate(Double($0))) }.compactMap {
        if case .play(let signature, _) = $0 { signature } else { nil }
    }
}

// MARK: Controller

@Test func controllerStopsAtTheCapAndSharesCuesByWeight() {
    let played = signaturesPlayed(makePlan())
    #expect(played.count == 180)
    #expect(played.filter { $0 == sigA }.count == 135)
    #expect(played.filter { $0 == sigB }.count == 45)
}

@Test func adaptationNightPlaysOnlyTheControlSoundUpToTheCap() {
    #expect(signaturesPlayed(makePlan(adaptation: true)) == Array(repeating: control, count: 180))
}

@Test func controllerStaysSilentWithoutAValidCeiling() {
    for bad in [1, Double.nan, .infinity, -Double.infinity] {
        #expect(signaturesPlayed(makePlan(ceiling: bad)).isEmpty)
    }
}

@Test func controllerWaitsForOnsetAndRespectsBothWindowEnds() {
    var controller = FakeCueController(plan: makePlan())
    #expect(controller.handle(estimate(1_000, onset: nil)) == [])
    #expect(controller.handle(estimate(10_800)).count == 1)
    #expect(controller.handle(estimate(10_811)) == [])
}

@Test func controllerStopsOnSignalLossAndResumesAfterAnInterruption() {
    var controller = FakeCueController(plan: makePlan())
    #expect(controller.handle(estimate(1_000, signalOK: false)) == [.stopCues(.signalLost)])
    #expect(controller.handle(.interruptionBegan) == [.stopCues(.interrupted)])
    #expect(controller.handle(estimate(1_010)) == [])
    #expect(controller.handle(.interruptionEnded) == [])
    #expect(controller.handle(estimate(1_020)) == [.play(sigA, level: level(-40))])
    #expect(
        controller.handle(estimate(1_030, stirring: true, signalOK: false))
            == [.stopCues(.stirring), .stopCues(.signalLost)])
}

// MARK: Engine

@Test func aFailedBeginNightEndsARunningNightButKeepsStreamsOpen() async throws {
    let engine = FakeNightAudioEngine()
    let events = engine.events()
    try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
    engine.failNext(with: NightAudioError.alreadyRunning)
    await #expect(throws: NightAudioError.alreadyRunning) {
        try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-20))
    }
    #expect(engine.ceiling == level(-40))
    engine.failNext(with: Boom())
    await #expect(throws: Boom.self) {
        try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-20))
    }
    #expect(engine.ceiling == nil)
    engine.send(.interruptionEnded)
    await engine.endNight()
    var seen: [AudioEvent] = []
    for await event in events { seen.append(event) }
    #expect(seen == [.interruptionEnded])
}

@Test func anInterruptionBlocksCuesUntilItEndsEvenAcrossNights() async throws {
    let engine = FakeNightAudioEngine()
    engine.send(.interruptionBegan)
    try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
    await #expect(throws: NightAudioError.cuesBlocked) {
        try await engine.play(signature: sigA, level: level(-50))
    }
    engine.send(.interruptionEnded)
    try await engine.play(signature: sigA, level: level(-200))
    #expect(engine.played == [.init(signature: sigA, level: level(-160))])
}

@Test func engineRecordsEveryCallInOrderIncludingFailures() async throws {
    let engine = FakeNightAudioEngine()
    _ = engine.events()
    _ = engine.micLevels()
    try? await engine.play(signature: sigA, level: level(-50))
    engine.failNext(with: Boom())
    _ = try? await engine.lowerCeiling(byDecibels: 3)
    await engine.stopCues()
    await engine.endNight()
    #expect(
        engine.calls == [
            .events, .micLevels, .play(signature: sigA, level: level(-50)),
            .lowerCeiling(byDecibels: 3), .stopCues, .endNight,
        ])
}

@Test func noReaderSeesAStopEventWhileACueStillSounds() async throws {
    let engine = FakeNightAudioEngine()
    try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
    let events = engine.events()
    let reader = Task {
        var sounding = 0
        for await event in events where event == .routeChanged {
            if engine.soundingLevel != nil { sounding += 1 }
        }
        return sounding
    }
    await withTaskGroup(of: Void.self) { group in
        for _ in 0..<200 {
            group.addTask { try? await engine.play(signature: sigA, level: level(-50)) }
            group.addTask { engine.send(.routeChanged) }
            group.addTask { _ = try? await engine.lowerCeiling(byDecibels: 0.1) }
        }
    }
    let ceiling = try #require(engine.ceiling)
    #expect(abs(ceiling.value - -60) < 0.001)
    #expect(engine.calls.count == 402)
    await engine.endNight()
    #expect(await reader.value == 0)
}

// MARK: Stores, hearing check and history

@Test func storesCanStartWithDataAndStillFollowTheRules() async throws {
    let id = UUID()
    let old = Subject(id: id, name: "Old", signatureID: sigA, studyApps: [], schedule: [])
    let new = Subject(id: id, name: "New", signatureID: sigA, studyApps: [], schedule: [])
    #expect(try await FakeSubjectStore(subjects: [old, new]).all() == [new])

    let score = SelfCheckScore(subjectID: id, date: start, score: 0.5)
    let scores = FakeSelfCheckStore(scores: [score, score])
    #expect(try await scores.scores(from: start, to: at(1)) == [score])
}

@Test func aFailedStoreCallChangesNothing() async throws {
    let store = FakeStudySessionStore()
    let session = try await store.begin(app: .paper, mode: .alone, at: start)
    store.failNext(with: Boom())
    await #expect(throws: Boom.self) { try await store.deleteAll() }
    #expect(try await store.sessions(from: start, to: at(1)) == [session])
    #expect(
        store.calls == [
            .begin(app: .paper, mode: .alone, at: start), .deleteAll,
            .sessions(from: start, to: at(1)),
        ])
}

@Test func aFailedHeardKeepsTheCheckRunning() async throws {
    let hearing = FakeHearingCheck(levelWhenHeard: level(-55))
    try await hearing.begin(signature: sigA, source: .earbuds)
    hearing.failNext(with: Boom())
    await #expect(throws: Boom.self) { try await hearing.heard() }
    #expect(try await hearing.heard() == level(-55))
    #expect(hearing.calls == [.begin(signature: sigA, source: .earbuds), .heard, .heard])
}

@Test func historyRecordsAndFailsOnRequest() async throws {
    let history = FakeSleepHistoryProvider()
    history.failNext(with: Boom())
    await #expect(throws: Boom.self) { try await history.stages(from: start, to: at(1)) }
    #expect(try await history.stages(from: start, to: at(1)).isEmpty)
    #expect(history.calls.count == 2)
}

// MARK: Hearing check linked to an engine

@Test func aFailedHeardDoesNotLetTheNightStart() async throws {
    let engine = FakeNightAudioEngine()
    let hearing = FakeHearingCheck(levelWhenHeard: level(-55), engine: engine)
    engine.send(.routeChanged)
    try await hearing.begin(signature: sigA, source: .earbuds)
    hearing.failNext(with: Boom())
    await #expect(throws: Boom.self) { try await hearing.heard() }
    await #expect(throws: NightAudioError.hearingCheckNeeded) {
        try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-55))
    }
    _ = try await hearing.heard()
    try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-55))
}

@Test func onlyACheckLinkedToTheSameEngineClearsTheRefusal() async throws {
    let engine = FakeNightAudioEngine()
    engine.send(.routeChanged)
    for other in [nil, FakeNightAudioEngine()] {
        let hearing = FakeHearingCheck(levelWhenHeard: level(-55), engine: other)
        try await hearing.begin(signature: sigA, source: .earbuds)
        _ = try await hearing.heard()
    }
    engine.send(.interruptionBegan)
    engine.send(.interruptionEnded)
    await #expect(throws: NightAudioError.hearingCheckNeeded) {
        try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-55))
    }
}

@Test func anInterruptionAloneDoesNotDemandANewCheck() async throws {
    let engine = FakeNightAudioEngine()
    engine.send(.interruptionBegan)
    engine.send(.interruptionEnded)
    try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-55))
}

@Test func aRouteChangeRacingWithHeardIsNeverLost() async throws {
    // Whichever comes first, the change is after the last completed check, so the night is refused.
    for _ in 0..<300 {
        let engine = FakeNightAudioEngine()
        let hearing = FakeHearingCheck(levelWhenHeard: level(-55), engine: engine)
        try await hearing.begin(signature: sigA, source: .earbuds)
        await withTaskGroup(of: Void.self) { group in
            group.addTask { _ = try? await hearing.heard() }
            group.addTask { engine.send(.routeChanged) }
            group.addTask { _ = engine.ceiling }
        }
        await #expect(throws: NightAudioError.hearingCheckNeeded) {
            try await engine.beginNight(
                source: .earbuds, noiseLevel: level(-50), ceiling: level(-55))
        }
    }
}

@Test func aRisingCheckStopsAtItsTopAndEndsByItself() async throws {
    let engine = FakeNightAudioEngine()
    let time = SetTime()
    let hearing = FakeHearingCheck(risingBy: 600, engine: engine, now: { time.now })
    let signature = SignatureID(rawValue: "sig-01")
    engine.send(.routeChanged)
    try await hearing.begin(signature: signature, source: .earbuds)
    time.advance(by: .milliseconds(200))
    #expect(hearing.sounding?.level == level(-20))
    time.advance(by: .seconds(5))
    #expect(hearing.sounding == nil)
    await #expect(throws: HearingCheckError.notRunning) { try await hearing.heard() }
    // A check that ended by itself doesn't count as completed.
    await #expect(throws: NightAudioError.hearingCheckNeeded) {
        try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
    }
    try await hearing.begin(signature: signature, source: .earbuds)
    #expect(try await hearing.heard().value <= -20)
}

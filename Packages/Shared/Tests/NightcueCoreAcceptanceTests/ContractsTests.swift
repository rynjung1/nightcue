import Foundation
import NightcueCore
import Testing

// Task 2. This file uses a plain `import`, so it compiles only if every initializer, type and
// requirement is public with the exact labels and types in docs/CONTRACTS.md.

private let time = Date(timeIntervalSince1970: 1_700_000_000)
private let subjectID = SubjectID()
private let signature = SignatureID(rawValue: "sig-03")

private let subject = Subject(
    id: subjectID, name: "MATH 239", signatureID: signature,
    studyApps: [.goodNotes, .quizlet],
    schedule: [WeeklySlot(weekday: 2, startMinute: 600, endMinute: 650)])

private let session = StudySession(
    id: UUID(), app: .googleDocs, subjectID: nil, subjectConfirmed: false,
    mode: .overMusic, start: time, end: nil)

private let plan = NightPlan(
    night: time,
    cued: [SubjectWeight(subjectID: subjectID, signatureID: signature, weight: 1)],
    uncuedControl: nil, isAdaptationNight: false,
    controlSignature: SignatureID(rawValue: "sig-control"),
    cueWindow: 900...10_800, cueInterval: 10, maxCueTime: 1_800,
    ceiling: DBFS(value: -42.5))

private let summary = NightSummary(
    plan: plan, lightsOut: time, sleepOnset: time.addingTimeInterval(600),
    cues: [
        CueEvent(time: time, signatureID: signature, level: DBFS(value: -45), pDeep: 0.95)
    ],
    stops: [.stirring, .capReached],
    healthStages: [
        SleepStageInterval(start: time, end: time.addingTimeInterval(60), stage: .deep)
    ])

/// Compares values, not bytes: a `Set` can encode its members in a different order each time.
private func expectEqualRoundTrip<T: Codable & Equatable>(_ value: T) throws {
    #expect(try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value)) == value)
}

/// For types that are not `Equatable` and hold no `Set`. Encodes, decodes and encodes again. Equal
/// bytes mean nothing was lost. A renamed key is caught by `aNightLoggedEarlierStillDecodes`.
private func expectRoundTrip<T: Codable>(_ value: T) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let first = try encoder.encode(value)
    let second = try encoder.encode(JSONDecoder().decode(T.self, from: first))
    #expect(first == second)
}

@Test func valueTypesSurviveACodableRoundTrip() throws {
    try expectEqualRoundTrip(subject)
    try expectEqualRoundTrip(session)
    try expectRoundTrip(summary)
    try expectEqualRoundTrip([SoundSource.earbuds, .speaker(distanceMeters: 1.5)])
    try expectRoundTrip(
        MicLevelSample(time: time, rms: DBFS(value: -60), cuePlaying: true))
    try expectRoundTrip(
        SleepEstimate(time: time, sleepOnset: nil, pDeep: 0.4, stirring: false, signalOK: true))
    try expectEqualRoundTrip(SelfCheckScore(subjectID: subjectID, date: time, score: 0.8))
}

@Test func decodedNightKeepsItsValues() throws {
    let decoded = try JSONDecoder().decode(
        NightSummary.self, from: JSONEncoder().encode(summary))
    #expect(decoded.plan.cueWindow == 900...10_800)
    #expect(decoded.plan.ceiling == DBFS(value: -42.5))
    #expect(decoded.plan.cued == plan.cued)
    #expect(decoded.cues.first?.level == DBFS(value: -45))
    #expect(decoded.stops == [.stirring, .capReached])
    #expect(decoded.healthStages.first?.stage == .deep)
}

@Test func aNightLoggedEarlierStillDecodes() throws {
    // Fixed text, never regenerated: if this fails, nights already on the phone are unreadable.
    let logged = """
        {
          "plan": {
            "night": 100, "isAdaptationNight": false,
            "cued": [{
              "subjectID": "00000000-0000-0000-0000-000000000001",
              "signatureID": "sig-03", "weight": 1
            }],
            "uncuedControl": "00000000-0000-0000-0000-000000000002",
            "controlSignature": "sig-control", "cueWindow": [900, 10800],
            "cueInterval": 10, "maxCueTime": 1800, "ceiling": {"value": -42.5}
          },
          "lightsOut": 200, "sleepOnset": 300,
          "cues": [{
            "time": 1300, "signatureID": "sig-03", "level": {"value": -45}, "pDeep": 0.95
          }],
          "stops": ["stirring"],
          "healthStages": [{"start": 400, "end": 500, "stage": "deep"}]
        }
        """
    let night = try JSONDecoder().decode(NightSummary.self, from: Data(logged.utf8))
    #expect(night.plan.night == Date(timeIntervalSinceReferenceDate: 100))
    #expect(night.plan.cued.first?.signatureID == signature)
    #expect(night.plan.uncuedControl?.uuidString.last == "2")
    #expect(night.plan.controlSignature.rawValue == "sig-control")
    #expect(night.plan.cueWindow == 900...10_800)
    #expect(night.plan.ceiling == DBFS(value: -42.5))
    #expect(night.lightsOut == Date(timeIntervalSinceReferenceDate: 200))
    #expect(night.sleepOnset == Date(timeIntervalSinceReferenceDate: 300))
    #expect(night.cues.first?.level == DBFS(value: -45))
    #expect(night.stops == [.stirring])
    #expect(night.healthStages.first?.stage == .deep)
}

@Test func rawValuesAreStable() {
    // Logged nights are stored with these strings, so renaming a case breaks old logs.
    #expect(
        StudyApp.allCases.map(\.rawValue)
            == ["goodNotes", "googleDocs", "quizlet", "paper", "inAppFlashcards"])
    #expect([ListeningMode.overMusic, .alone].map(\.rawValue) == ["overMusic", "alone"])
    #expect(
        [
            StopReason.stirring, .signalLost, .windowEnded, .capReached, .routeChanged,
            .interrupted, .userEnded,
        ].map(\.rawValue) == [
            "stirring", "signalLost", "windowEnded", "capReached", "routeChanged",
            "interrupted", "userEnded",
        ])
    #expect(
        [SleepStage.awake, .rem, .core, .deep, .unknown].map(\.rawValue)
            == ["awake", "rem", "core", "deep", "unknown"])
}

@Test func quieterLevelsCompareAsLower() {
    #expect(DBFS(value: -60) < DBFS(value: -42.5))
    #expect(min(DBFS(value: -10), DBFS(value: -50)) == DBFS(value: -50))
}

@Test func actionsEventsAndErrorsAreEquatable() {
    let level = DBFS(value: -50)
    #expect(CueAction.play(signature, level: level) == .play(signature, level: level))
    #expect(CueAction.lowerCeiling(byDecibels: 3) != .lowerCeiling(byDecibels: 6))
    #expect(CueAction.stopCues(.stirring) != .stopCues(.signalLost))
    #expect(AudioEvent.interruptionBegan != .interruptionEnded)
    #expect(NightAudioError.notRunning != .invalidCeilingReduction)
    #expect(NightAudioError.alreadyRunning != .invalidLevel)
    #expect(HearingCheckError.notRunning == .notRunning)
    #expect(StoreError.notFound == .notFound)
}

// MARK: Every protocol can be implemented from outside the module with exactly these members.

private struct Clock: NightcueClock {
    var now: Date { time }
}

private struct Subjects: SubjectStore {
    func all() async throws -> [Subject] { [] }
    func save(_ subject: Subject) async throws {}
    func delete(_ id: SubjectID) async throws {}
    func deleteAll() async throws {}
}

private struct Sessions: StudySessionStore {
    func begin(app: StudyApp, mode: ListeningMode, at time: Date) async throws -> StudySession {
        session
    }
    func finish(_ id: UUID, at time: Date, confirmed: Bool) async throws {}
    func assign(subject: SubjectID, to session: UUID, confirmed: Bool) async throws {}
    func sessions(from: Date, to: Date) async throws -> [StudySession] { [] }
    func deleteAll() async throws {}
}

private struct Nights: NightLogStore {
    func save(_ summary: NightSummary) async throws {}
    func nights(last count: Int) async throws -> [NightSummary] { [] }
    func deleteAll() async throws {}
}

private struct SelfChecks: SelfCheckStore {
    func save(_ score: SelfCheckScore) async throws {}
    func scores(from: Date, to: Date) async throws -> [SelfCheckScore] { [] }
    func deleteAll() async throws {}
}

private struct Player: StudySoundPlayer {
    var isPlaying: Bool { get async { false } }
    func start(signature: SignatureID, mode: ListeningMode) async throws {}
    func stop() async {}
}

private struct Engine: NightAudioEngine {
    func beginNight(source: SoundSource, noiseLevel: DBFS, ceiling: DBFS) async throws {}
    func play(signature: SignatureID, level: DBFS) async throws {}
    func lowerCeiling(byDecibels decibels: Double) async throws -> DBFS {
        throw NightAudioError.notRunning
    }
    func stopCues() async {}
    func endNight() async {}
    func events() -> AsyncStream<AudioEvent> { AsyncStream { $0.finish() } }
    func micLevels() -> AsyncStream<MicLevelSample> { AsyncStream { $0.finish() } }
}

private struct Hearing: HearingCheck {
    func begin(signature: SignatureID, source: SoundSource) async throws {}
    func heard() async throws -> DBFS { throw HearingCheckError.notRunning }
    func cancel() async {}
}

private struct Signals: SleepSignalSource {
    func estimates(mic: AsyncStream<MicLevelSample>, lightsOut: Date) -> AsyncStream<SleepEstimate>
    {
        AsyncStream { $0.finish() }
    }
}

private struct History: SleepHistoryProvider {
    func stages(from: Date, to: Date) async throws -> [SleepStageInterval] { [] }
}

private struct Planner: NightPlanning {
    func plan(
        night: Date, sessions: [StudySession], subjects: [Subject],
        history: [NightSummary], ceiling: DBFS
    ) -> NightPlan { NightcueCoreAcceptanceTests.plan }
}

private struct Controller: CueControlling {
    mutating func handle(_ estimate: SleepEstimate) -> [CueAction] { [] }
    mutating func handle(_ event: AudioEvent) -> [CueAction] { [.stopCues(.routeChanged)] }
}

@Test func protocolsWorkAsExistentials() async throws {
    let clock: any NightcueClock = Clock()
    #expect(clock.now == time)
    let stores: [any Sendable] = [Subjects(), Sessions(), Nights(), SelfChecks(), Player()]
    #expect(stores.count == 5)
    let engine: any NightAudioEngine = Engine()
    await #expect(throws: NightAudioError.notRunning) {
        try await engine.lowerCeiling(byDecibels: 3)
    }
    let others: [any Sendable] = [Hearing(), Signals(), History(), Planner()]
    #expect(others.count == 4)
    var controller: any CueControlling = Controller()
    #expect(controller.handle(.routeChanged) == [.stopCues(.routeChanged)])
}

@Test func eventsAndActionsCanBeLoggedAndReplayed() throws {
    let events: [AudioEvent] = [.routeChanged, .interruptionBegan, .interruptionEnded]
    let actions: [CueAction] = [
        .play(SignatureID(rawValue: "sig-01"), level: DBFS(value: -42.5)),
        .lowerCeiling(byDecibels: 3), .stopCues(.stirring),
    ]
    let (encoder, decoder) = (JSONEncoder(), JSONDecoder())
    #expect(try decoder.decode([AudioEvent].self, from: encoder.encode(events)) == events)
    #expect(try decoder.decode([CueAction].self, from: encoder.encode(actions)) == actions)
}

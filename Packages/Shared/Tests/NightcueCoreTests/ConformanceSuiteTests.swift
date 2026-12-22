import Foundation
import NightcueCore
import NightcueTestSupport
import Testing

// The manager's acceptance tests plant 50 faults in the conformance suites. These add faults for the
// rules those don't reach, and check that correct code which differs from the fakes still passes.

private struct Refused: Error {}
private let start = Date(timeIntervalSince1970: 1_800_000_000)
private func level(_ value: Double) -> DBFS { DBFS(value: value) }

// MARK: Audio

private enum AudioFault: CaseIterable {
    case none, playsTooQuietly, remembersLastNightsCeiling, closesStreamsOnAFailedStart
    case neverSaysCuePlaying, sharesOneMicStream, demandsACheckAfterAnInterruption
    case cannotLowerDuringAnInterruption, refusesToRestartACheck
    case refusesSpeakers, hasStreamsOnlyOnTheFirstNight, replaysOldSamples
    case startsDespiteAnError, closesStreamsWhenACheckIsNeeded
    case notificationCancelsTheCheck, keepsTheOldCheckSound, hearsTooQuietly

    var rule: String? {
        switch self {
        case .none: nil
        case .playsTooQuietly: "engine.play"
        case .remembersLastNightsCeiling: "engine.endNight"
        case .closesStreamsOnAFailedStart: "engine.streamsStayOpen"
        case .neverSaysCuePlaying: "engine.cuePlaying"
        case .sharesOneMicStream: "engine.independentStreams"
        case .demandsACheckAfterAnInterruption: "engine.hearingCheckNeeded"
        case .cannotLowerDuringAnInterruption: "engine.interruptionBlocks"
        case .refusesToRestartACheck, .keepsTheOldCheckSound: "hearing.restart"
        case .refusesSpeakers: "engine.speaker"
        case .hasStreamsOnlyOnTheFirstNight: "engine.streamsEveryNight"
        case .replaysOldSamples: "engine.independentStreams"
        case .startsDespiteAnError: "engine.interruptionBlocks"
        case .closesStreamsWhenACheckIsNeeded: "engine.streamsStayOpen"
        case .notificationCancelsTheCheck: "hearing.ignoresRouteNotifications"
        case .hearsTooQuietly: "hearing.level"
        }
    }
}

/// With `.none`, a correct engine that differs from the fake as a real one might: levels pass
/// through linear gain, silence has no level, a night can't start during an interruption, the
/// microphone also picks up the room, and the hearing check's sound rises by 2 dB per second.
private actor VariantRig: AudioConformanceRig {
    private final class Engine: NightAudioEngine {
        let rig: VariantRig
        let base: FakeNightAudioEngine
        let sharedMic: AsyncStream<MicLevelSample>
        init(_ rig: VariantRig, _ base: FakeNightAudioEngine) {
            self.rig = rig
            self.base = base
            sharedMic = base.micLevels()
        }
        func beginNight(source: SoundSource, noiseLevel: DBFS, ceiling: DBFS) async throws {
            if rig.fault == .refusesSpeakers, source != .earbuds { throw Refused() }
            let ceiling = try await rig.willBegin(ceiling)
            do {
                try await base.beginNight(source: source, noiseLevel: noiseLevel, ceiling: ceiling)
            } catch {
                let isStale = error as? NightAudioError == .hearingCheckNeeded
                if rig.fault == .closesStreamsOnAFailedStart
                    || rig.fault == .closesStreamsWhenACheckIsNeeded && isStale
                {
                    await base.endNight()
                }
                throw error
            }
            if rig.fault == .startsDespiteAnError, await rig.interrupted { throw Refused() }
        }
        func play(signature: SignatureID, level: DBFS) async throws {
            let quieter = rig.fault == .playsTooQuietly ? 5.0 : 0
            try await base.play(signature: signature, level: DBFS(value: level.value - quieter))
        }
        func lowerCeiling(byDecibels decibels: Double) async throws -> DBFS {
            if rig.fault == .cannotLowerDuringAnInterruption, await rig.interrupted {
                throw NightAudioError.cuesBlocked
            }
            return try await base.lowerCeiling(byDecibels: decibels)
        }
        func stopCues() async { await base.stopCues() }
        func endNight() async { await base.endNight() }
        func events() -> AsyncStream<AudioEvent> {
            if rig.fault == .hasStreamsOnlyOnTheFirstNight, base.calls.contains(.endNight) {
                return AsyncStream { $0.finish() }
            }
            return base.events()
        }
        func micLevels() -> AsyncStream<MicLevelSample> {
            // The fake engine holds the shared stream open, so a replayed sample goes to all.
            if rig.fault == .replaysOldSamples {
                defer {
                    base.send(MicLevelSample(time: start, rms: level(0), cuePlaying: false))
                }
                return base.micLevels()
            }
            return rig.fault == .sharesOneMicStream ? sharedMic : base.micLevels()
        }
    }

    private struct Check: HearingCheck {
        let rig: VariantRig
        let base: FakeHearingCheck
        func begin(signature: SignatureID, source: SoundSource) async throws {
            if rig.fault == .refusesToRestartACheck, base.calls.last?.isBegin == true {
                throw Refused()
            }
            try await base.begin(signature: signature, source: source)
            await rig.checkBegan(signature)
        }
        func heard() async throws -> DBFS {
            let risen = await rig.risenLevel()
            _ = try await base.heard()
            return DBFS(value: risen.value - (rig.fault == .hearsTooQuietly ? 5 : 0))
        }
        func cancel() async { await base.cancel() }
    }

    nonisolated let fault: AudioFault
    private nonisolated let base = FakeNightAudioEngine()
    private nonisolated let check: FakeHearingCheck
    private var lastCeiling: DBFS?
    var interrupted = false
    private var wasInterrupted = false
    private var checkBeganAt = ContinuousClock.now
    private var firstCheckSound: SignatureID?

    init(fault: AudioFault) {
        self.fault = fault
        check = FakeHearingCheck(levelWhenHeard: level(-52.5), engine: base)
    }

    private nonisolated let engines = EngineBox()
    nonisolated var engine: any NightAudioEngine { engines.get { Engine(self, base) } }
    nonisolated var hearingCheck: any HearingCheck { Check(rig: self, base: check) }

    private func willBegin(_ ceiling: DBFS) throws -> DBFS {
        if fault == .demandsACheckAfterAnInterruption, wasInterrupted {
            throw NightAudioError.hearingCheckNeeded
        }
        if interrupted, base.ceiling == nil, fault != .startsDespiteAnError { throw Refused() }
        defer { lastCeiling = ceiling }
        guard fault == .remembersLastNightsCeiling, let lastCeiling else { return ceiling }
        return min(lastCeiling, ceiling)
    }

    func soundingCue() async -> SoundingSound? {
        guard var sound = base.sounding, sound.level.value > -160 else { return nil }
        let gain = Float(pow(10, sound.level.value / 20))
        sound.level = level(20 * log10(Double(gain)))
        return sound
    }
    private func checkBegan(_ signature: SignatureID) {
        checkBeganAt = .now
        firstCheckSound = firstCheckSound ?? signature
    }
    private func risenLevel() -> DBFS {
        level(-70 + 2 * ((ContinuousClock.now - checkBeganAt) / .seconds(1)))
    }
    func soundingHearingCheck() async -> SoundingSound? {
        guard var sound = check.sounding else { return nil }
        sound.level = risenLevel()
        if fault == .keepsTheOldCheckSound, let firstCheckSound {
            sound.signature = firstCheckSound
        }
        return sound
    }
    func notifyRouteWithoutChange() async {
        guard fault == .notificationCancelsTheCheck else { return }
        base.send(.interruptionBegan)
        base.send(.interruptionEnded)
    }
    func changeOutputDevice() async { base.send(.routeChanged) }
    func beginInterruption() async {
        interrupted = true
        wasInterrupted = true
        base.send(.interruptionBegan)
    }
    func endInterruption() async {
        interrupted = false
        base.send(.interruptionEnded)
    }
    func feedMicrophone(_ input: MicrophoneInput) async {
        let sounding = base.sounding != nil && fault != .neverSaysCuePlaying
        let fed = input == .silence ? -160.0 : -0.001
        for (value, cue) in [(-52.3, false), (fed, sounding), (-48.9, false)] {
            base.send(MicLevelSample(time: start, rms: level(value), cuePlaying: cue))
        }
    }
}

/// Makes the engine once, on first use. `@unchecked Sendable` is safe because the lock guards it.
private final class EngineBox: @unchecked Sendable {
    private let lock = NSLock()
    private var engine: (any NightAudioEngine)?
    func get(_ make: () -> any NightAudioEngine) -> any NightAudioEngine {
        lock.withLock {
            let made = engine ?? make()
            engine = made
            return made
        }
    }
}

extension FakeHearingCheck.Call {
    fileprivate var isBegin: Bool { if case .begin = self { true } else { false } }
}

@Test(.timeLimit(.minutes(1)), arguments: AudioFault.allCases)
private func audioSuitesCatch(_ fault: AudioFault) async {
    let found =
        await NightAudioEngineConformance.run { VariantRig(fault: fault) }
        + HearingCheckConformance.run { VariantRig(fault: fault) }
    if let rule = fault.rule {
        #expect(found.map(\.rule).contains(rule), "\(found)")
    } else {
        #expect(found == [])
    }
}

// MARK: Stores

/// A correct store with study rules like the ones in ws1's brief: it drops sessions under 5 minutes
/// and reopens a session when the same app comes back within 2 minutes.
private actor StoreWithRules: StudySessionStore {
    private var kept: [StudySession] = []

    func begin(app: StudyApp, mode: ListeningMode, at time: Date) throws -> StudySession {
        if let index = kept.firstIndex(where: {
            $0.app == app && $0.end.map { abs(time.timeIntervalSince($0)) < 120 } ?? false
        }) {
            kept[index].end = nil
            return kept[index]
        }
        let session = StudySession(
            id: UUID(), app: app, subjectID: UUID(), subjectConfirmed: false, mode: mode,
            start: time, end: nil)
        kept.append(session)
        return session
    }
    func finish(_ id: UUID, at time: Date) throws {
        let index = try index(of: id)
        guard time >= kept[index].start else { throw StoreError.endBeforeStart }
        kept[index].end = time
        if time.timeIntervalSince(kept[index].start) < 300 { kept.remove(at: index) }
    }
    func assign(subject: SubjectID, to session: UUID, confirmed: Bool) throws {
        let index = try index(of: session)
        kept[index].subjectID = subject
        kept[index].subjectConfirmed = confirmed
    }
    func sessions(from: Date, to: Date) -> [StudySession] {
        kept.filter { $0.start >= from && $0.start < to }.sorted { $0.start < $1.start }
    }
    func deleteAll() { kept = [] }
    private func index(of id: UUID) throws -> Int {
        guard let index = kept.firstIndex(where: { $0.id == id }) else { throw StoreError.notFound }
        return index
    }
}

@Test func aStoreWithStudyRulesPasses() async {
    #expect(await StudySessionStoreConformance.run { StoreWithRules() } == [])
}

private struct AlteringSessions: StudySessionStore {
    enum Fault: CaseIterable {
        case notEmpty, forgetsMode, finishMovesStart
        var rule: String {
            switch self {
            case .notEmpty: "session.empty"
            case .forgetsMode: "session.begin"
            case .finishMovesStart: "session.finish"
            }
        }
    }
    let fault: Fault
    let base: FakeStudySessionStore

    init(fault: Fault) {
        self.fault = fault
        let old = StudySession(
            id: UUID(), app: .paper, subjectID: nil, subjectConfirmed: false, mode: .alone,
            start: start, end: start + 1_800)
        base = FakeStudySessionStore(sessions: fault == .notEmpty ? [old] : [])
    }

    func begin(app: StudyApp, mode: ListeningMode, at time: Date) async throws -> StudySession {
        try await base.begin(app: app, mode: fault == .forgetsMode ? .alone : mode, at: time)
    }
    func finish(_ id: UUID, at time: Date) async throws { try await base.finish(id, at: time) }
    func assign(subject: SubjectID, to session: UUID, confirmed: Bool) async throws {
        try await base.assign(subject: subject, to: session, confirmed: confirmed)
    }
    func sessions(from: Date, to: Date) async throws -> [StudySession] {
        try await base.sessions(from: from, to: to).map {
            var session = $0
            if fault == .finishMovesStart, session.end != nil { session.start += 1 }
            return session
        }
    }
    func deleteAll() async throws { try await base.deleteAll() }
}

@Test(arguments: AlteringSessions.Fault.allCases)
private func sessionSuiteCatchesAlso(_ fault: AlteringSessions.Fault) async {
    let found = await StudySessionStoreConformance.run { AlteringSessions(fault: fault) }
    #expect(found.map(\.rule).contains(fault.rule), "\(found)")
}

/// Loses part of what it saves, or starts with something in it.
private struct LossyStore: SubjectStore, NightLogStore, SelfCheckStore {
    enum Fault { case notEmpty, losesData }
    let fault: Fault
    let subjects: FakeSubjectStore
    let nights: FakeNightLogStore
    let scores: FakeSelfCheckStore

    init(_ fault: Fault) {
        self.fault = fault
        let full = fault == .notEmpty
        let id = UUID()
        let signature = SignatureID(rawValue: "sig-01")
        let plan = NightPlan(
            night: start, cued: [], uncuedControl: nil, isAdaptationNight: true,
            controlSignature: signature, cueWindow: 900...10_800, cueInterval: 10,
            maxCueTime: 1_800, ceiling: level(-40))
        let night = NightSummary(
            plan: plan, lightsOut: start, sleepOnset: nil, cues: [], stops: [], healthStages: [])
        // A date inside the range that the suite asks for.
        let day = Calendar.current.startOfDay(for: start + 36 * 3_600)
        subjects = FakeSubjectStore(
            subjects: full
                ? [
                    Subject(
                        id: id, name: "Old", signatureID: signature, studyApps: [], schedule: [])
                ]
                : [])
        nights = FakeNightLogStore(nights: full ? [night] : [])
        scores = FakeSelfCheckStore(
            scores: full ? [SelfCheckScore(subjectID: id, date: day, score: 1)] : [])
    }

    func all() async throws -> [Subject] { try await subjects.all() }
    func save(_ subject: Subject) async throws {
        var subject = subject
        if fault == .losesData { subject.schedule = [] }
        try await subjects.save(subject)
    }
    func delete(_ id: SubjectID) async throws { try await subjects.delete(id) }
    func save(_ summary: NightSummary) async throws {
        var summary = summary
        if fault == .losesData { summary.healthStages = [] }
        try await nights.save(summary)
    }
    func nights(last count: Int) async throws -> [NightSummary] {
        try await nights.nights(last: count)
    }
    func save(_ score: SelfCheckScore) async throws {
        if fault == .losesData {
            // Keeps one score per day, whatever the subject.
            let sameDay = try await scores.scores(from: score.date, to: score.date + 1)
            if !sameDay.isEmpty { return }
        }
        try await scores.save(score)
    }
    func scores(from: Date, to: Date) async throws -> [SelfCheckScore] {
        try await scores.scores(from: from, to: to)
    }
    func deleteAll() async throws {
        try await subjects.deleteAll()
        try await nights.deleteAll()
        try await scores.deleteAll()
    }
}

@Test func storeSuitesCatchLeftoversAndLostData() async {
    for (fault, rule) in [(LossyStore.Fault.notEmpty, "empty"), (.losesData, "save")] {
        let subjects = await SubjectStoreConformance.run { LossyStore(fault) }
        #expect(subjects.map(\.rule).contains("subject.\(rule)"), "\(subjects)")
        let nights = await NightLogStoreConformance.run { LossyStore(fault) }
        #expect(nights.map(\.rule).contains("night.\(rule)"), "\(nights)")
        let scores = await SelfCheckStoreConformance.run { LossyStore(fault) }
        #expect(scores.map(\.rule).contains("score.\(rule)"), "\(scores)")
    }
}

// MARK: Hanging code

/// `deleteAll` never returns and ignores cancellation.
private struct HangingStore: SubjectStore {
    let base = FakeSubjectStore()
    func all() async throws -> [Subject] { try await base.all() }
    func save(_ subject: Subject) async throws { try await base.save(subject) }
    func delete(_ id: SubjectID) async throws { try await base.delete(id) }
    func deleteAll() async throws { await hang() }
}

private func hang() async {
    await Task.detached { try? await Task.sleep(for: .seconds(3_600)) }.value
}

/// An engine that deadlocks when the output changes.
private struct HangingRig: AudioConformanceRig {
    let base = FakeAudioRig()
    var engine: any NightAudioEngine { base.engine }
    var hearingCheck: any HearingCheck { base.hearingCheck }
    func soundingCue() async -> SoundingSound? { await base.soundingCue() }
    func soundingHearingCheck() async -> SoundingSound? { await base.soundingHearingCheck() }
    func notifyRouteWithoutChange() async { await base.notifyRouteWithoutChange() }
    func changeOutputDevice() async { await hang() }
    func beginInterruption() async { await base.beginInterruption() }
    func endInterruption() async { await base.endInterruption() }
    func feedMicrophone(_ input: MicrophoneInput) async { await base.feedMicrophone(input) }
}

@Test(.timeLimit(.minutes(1))) func aCallThatNeverReturnsIsReportedAndLeftBehind() async {
    let clock = ContinuousClock()
    let began = clock.now
    let found = await SubjectStoreConformance.run { HangingStore() }
    #expect(found.map(\.rule) == ["subject.deleteAll"])
    let hearing = await HearingCheckConformance.run { HangingRig() }
    #expect(hearing.map(\.rule) == ["hearing.stops", "hearing.routeCancels"])
    #expect(clock.now - began < .seconds(20))
}

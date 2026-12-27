import Foundation
import NightcueCore
@testable import NightcueTestSupport
import Testing

// The manager's acceptance tests plant faults in the conformance suites. These add faults for the
// rules those don't reach, and check that correct code which differs from the fakes still passes.

private struct Refused: Error {}
private let start = Date(timeIntervalSince1970: 1_700_000_000)
private func level(_ value: Double) -> DBFS { DBFS(value: value) }

extension SetTime {
    /// For the suites: waiting moves the time on at once.
    fileprivate var forSuite: SuiteTime {
        SuiteTime(
            now: { self.now },
            wait: {
                self.advance(by: $0)
                await Task.yield()
            })
    }
}

// MARK: Audio

private enum AudioFault: CaseIterable {
    case none, playsTooQuietly, remembersLastNightsCeiling, closesStreamsOnAFailedStart
    case neverSaysCuePlaying, sharesOneMicStream, demandsACheckAfterAnInterruption
    case cannotLowerDuringAnInterruption, refusesToRestartACheck
    case refusesSpeakers, hasStreamsOnlyOnTheFirstNight, replaysOldSamples
    case startsDespiteAnError, closesStreamsWhenACheckIsNeeded
    case notificationCancelsTheCheck, keepsTheOldCheckSound, hearsTooQuietly
    case jumpsUp, startsLoudOnASpeaker, nextCheckStartsWhereTheLastEnded
    case staysAtTheFloor, startsAtNegativeInfinity, speedsUpLate, fallsSilentLate
    case noiseReturnsAfterAnInterruption, startsJustUnderTheRange
    case noiseReturnsAfterACallWithAnOutputChange, noiseReturnsOnASecondOutputChange
    case risesThenFallsBack, stallsJustBelowTheTop
    case noiseReturnsWithANewCue, noNoiseOnTheNightAfterACall, noiseLimitIsSilence

    var rule: String? {
        switch self {
        // A Float gain can put -160 a hair lower, which is no fault.
        case .none, .startsJustUnderTheRange: nil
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
        case .noiseReturnsAfterAnInterruption, .noiseReturnsAfterACallWithAnOutputChange,
            .noiseReturnsOnASecondOutputChange, .noiseReturnsWithANewCue,
            .noNoiseOnTheNightAfterACall:
            "engine.noise"
        case .noiseLimitIsSilence: "engine.noiseLevel"
        case .risesThenFallsBack, .stallsJustBelowTheTop: "hearing.fadesIn"
        case .notificationCancelsTheCheck: "hearing.ignoresRouteNotifications"
        case .hearsTooQuietly: "hearing.level"
        case .jumpsUp, .startsLoudOnASpeaker, .nextCheckStartsWhereTheLastEnded,
            .staysAtTheFloor, .startsAtNegativeInfinity, .speedsUpLate, .fallsSilentLate:
            "hearing.fadesIn"
        }
    }
}

/// With `.none`, a correct engine that differs from the fake as a real one might: levels pass
/// through linear gain, silence has no level, a night can't start during an interruption, the
/// microphone also picks up the room, a cue lasts only half a second, and the hearing check rises as fast as allowed, in the
/// largest steps allowed, and stays at its top level for almost as long as allowed.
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
            await rig.checkBegan(signature, source)
        }
        func heard() async throws -> DBFS {
            let risen = await rig.risenLevel()
            if await rig.checkHasEnded { await base.cancel() }
            _ = try await base.heard()
            await rig.checkEnded(at: risen)
            return DBFS(value: max(risen.value, -160) - (rig.fault == .hearsTooQuietly ? 5 : 0))
        }
        func cancel() async { await base.cancel() }
    }

    nonisolated let fault: AudioFault
    private nonisolated let base = FakeNightAudioEngine()
    private nonisolated let check: FakeHearingCheck
    private var lastCeiling: DBFS?
    var interrupted = false
    private var wasInterrupted = false
    private var changedDuringACall = false
    private var outputChanges = 0
    private let time: SetTime
    private var checkBeganAt: ContinuousClock.Instant
    private var firstCheckSound: SignatureID?
    private var checkStart = -80.0
    private var lastHeard: DBFS?

    init(fault: AudioFault, time: SetTime) {
        self.fault = fault
        self.time = time
        checkBeganAt = time.now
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
    func noiseLevel() async -> DBFS? {
        let returns =
            switch fault {
            case .noiseReturnsAfterAnInterruption: wasInterrupted && !interrupted
            case .noiseReturnsAfterACallWithAnOutputChange: changedDuringACall && !interrupted
            case .noiseReturnsOnASecondOutputChange: outputChanges == 2
            case .noiseReturnsWithANewCue: base.sounding != nil
            default: false
            }
        if returns, base.ceiling != nil { return level(-50) }
        if fault == .noNoiseOnTheNightAfterACall, wasInterrupted { return nil }
        if fault == .noiseLimitIsSilence, base.noiseLevel == level(-30) { return level(-160) }
        return base.noiseLevel
    }
    func passAudioTime(_ seconds: Double) async { base.passAudioTime(seconds * 10) }
    func denyMicrophone() async { base.denyMicrophone() }
    private func checkBegan(_ signature: SignatureID, _ source: SoundSource) {
        checkBeganAt = time.now
        checkStart = -80
        if fault == .startsLoudOnASpeaker, source != .earbuds { checkStart = -60 }
        if fault == .nextCheckStartsWhereTheLastEnded, let lastHeard {
            checkStart = lastHeard.value
        }
        firstCheckSound = firstCheckSound ?? signature
    }
    /// It reaches -20 after 12 s.
    private var checkHasEnded: Bool { time.now - checkBeganAt > .seconds(21.5) }
    private func risenLevel() -> DBFS {
        let seconds = (time.now - checkBeganAt) / .seconds(1)
        if fault == .staysAtTheFloor { return level(seconds < 0.15 ? -160 : -80) }
        if fault == .startsAtNegativeInfinity, seconds < 0.15 { return level(-.infinity) }
        if fault == .startsJustUnderTheRange, seconds < 0.1 {
            return level(20 * log10(Double(Float(pow(10, -160.0 / 20)))) - 1e-7)
        }
        if fault == .risesThenFallsBack, seconds > 2 { return level(-80) }
        if fault == .speedsUpLate {
            return level(min(-80 + 2 * seconds + max(0, 8 * (seconds - 15)), -20))
        }
        let jump = fault == .jumpsUp && seconds > 0.5 ? 6.0 : 0
        let top = fault == .stallsJustBelowTheTop ? -21.0 : -20
        return level(min(checkStart + jump + (10 * seconds).rounded(.down) / 2, top))
    }
    private func checkEnded(at level: DBFS) { lastHeard = level }
    func soundingHearingCheck() async -> SoundingSound? {
        guard var sound = check.sounding, !checkHasEnded else { return nil }
        if fault == .fallsSilentLate, time.now - checkBeganAt > .seconds(10) {
            return nil
        }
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
    func changeOutputDevice() async {
        outputChanges += 1
        if interrupted { changedDuringACall = true }
        base.send(.routeChanged)
    }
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
        guard base.isCapturing else { return }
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
    let time = SetTime()
    let found =
        await NightAudioEngineConformance.run { VariantRig(fault: fault, time: time) }
        + HearingCheckConformance.run(time: time.forSuite) { VariantRig(fault: fault, time: time) }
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
            kept[index].endConfirmed = false
            return kept[index]
        }
        let session = StudySession(
            id: UUID(), app: app, subjectID: UUID(), subjectConfirmed: false, mode: mode,
            start: time, end: nil)
        kept.append(session)
        return session
    }
    func finish(_ id: UUID, at time: Date, confirmed: Bool) throws {
        let index = try index(of: id)
        guard time.timeIntervalSince(kept[index].start) >= 0 else {
            throw StoreError.endBeforeStart
        }
        kept[index].end = time
        kept[index].endConfirmed = confirmed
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
        case ignoresAFlagForTheSameEnd, aConfirmedEndStaysConfirmed
        case aRefusedFinishUnconfirms, assignUnconfirmsTheEnd
        var rule: String {
            switch self {
            case .notEmpty: "session.empty"
            case .forgetsMode: "session.begin"
            case .finishMovesStart: "session.finish"
            case .ignoresAFlagForTheSameEnd, .aConfirmedEndStaysConfirmed:
                "session.finishReplaces"
            case .aRefusedFinishUnconfirms: "session.endBeforeStart"
            case .assignUnconfirmsTheEnd: "session.assign"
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
    func finish(_ id: UUID, at time: Date, confirmed: Bool) async throws {
        let old = try await stored(id)
        if fault == .ignoresAFlagForTheSameEnd, old?.end == time { return }
        if fault == .aRefusedFinishUnconfirms, let old, let end = old.end, time < old.start {
            try await base.finish(id, at: end, confirmed: false)
        }
        let stays = fault == .aConfirmedEndStaysConfirmed && old?.endConfirmed == true
        try await base.finish(id, at: time, confirmed: confirmed || stays)
    }
    func assign(subject: SubjectID, to session: UUID, confirmed: Bool) async throws {
        try await base.assign(subject: subject, to: session, confirmed: confirmed)
        if fault == .assignUnconfirmsTheEnd, let end = try await stored(session)?.end {
            try await base.finish(session, at: end, confirmed: false)
        }
    }
    private func stored(_ id: UUID) async throws -> StudySession? {
        try await base.sessions(from: .distantPast, to: .distantFuture).first { $0.id == id }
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

// MARK: Study player

/// Starts a second loop when asked for the signature that is already playing.
private struct LoopsTwiceRig: StudySoundRig {
    let fake = FakeStudySoundPlayer()
    var player: any StudySoundPlayer { fake }
    func playingSignatures() async -> [SignatureID] {
        guard let playing = fake.playing else { return [] }
        let starts = fake.calls.filter {
            if case .start(playing, _) = $0 { true } else { false }
        }
        return Array(repeating: playing, count: starts.count)
    }
    func unplugHeadphones() async { fake.stopByItself() }
    func switchHeadphones() async { fake.switchHeadphones() }
}

/// Stops its loop when asked whether it plays.
private struct StopsWhenAskedRig: StudySoundRig, StudySoundPlayer {
    let fake = FakeStudySoundPlayer()
    var player: any StudySoundPlayer { self }
    var isPlaying: Bool {
        get async {
            let answer = await fake.isPlaying
            fake.stopByItself()
            return answer
        }
    }
    func start(signature: SignatureID, mode: ListeningMode) async throws {
        try await fake.start(signature: signature, mode: mode)
    }
    func stop() async { await fake.stop() }
    func playingSignatures() async -> [SignatureID] { fake.playing.map { [$0] } ?? [] }
    func unplugHeadphones() async { fake.stopByItself() }
    func switchHeadphones() async { fake.switchHeadphones() }
}

@Test func theStudySuiteCatchesAPlayerThatStopsWhenAsked() async {
    let found = await StudySoundPlayerConformance.run { StopsWhenAskedRig() }
    #expect(found.map(\.rule).contains("player.isPlaying"), "\(found)")
}

@Test func theStudySuiteCatchesASecondLoopOfTheSameSound() async {
    let found = await StudySoundPlayerConformance.run { LoopsTwiceRig() }
    #expect(found.map(\.rule).contains("player.start"), "\(found)")
}

/// The loop that the suite plays before it switches the headphones.
private let firstLoop = SignatureID(rawValue: "sig-01")

/// Deals with other headphones in a set time of its own, so that nothing depends on the machine.
private struct HeadphonesRig: StudySoundRig, StudySoundPlayer {
    enum Return {
        /// This long after the switch.
        case after(Duration)
        /// While the suite asks `isPlaying`, so after it has looked at the loops.
        case betweenTwoCalls
        /// In time by its own clock, but the process stands still for 10 s just before. It gets its
        /// turn two rounds later.
        case afterAStall
        /// At once, but as two loops.
        case twice
        /// Within 2 s, and again after it fell silent once more.
        case again
        /// Not at all, but after `stop()` the old loop is heard at a single look.
        case forAMomentAfterStop
    }
    private struct State {
        var switched: ContinuousClock.Instant?
        var rounds = 0
    }
    let comesBack: Return
    let fake = FakeStudySoundPlayer()
    let time = SetTime()
    private let state = Locked(State())

    init(_ comesBack: Return) { self.comesBack = comesBack }

    var player: any StudySoundPlayer { self }
    var forSuite: SuiteTime {
        SuiteTime(now: { time.now }, wait: { await wait($0) })
    }
    private func wait(_ duration: Duration) async {
        time.advance(by: duration)
        let (switched, rounds) = state.withLock {
            if $0.switched != nil { $0.rounds += 1 }
            return ($0.switched, $0.rounds)
        }
        guard let switched else { return }
        switch comesBack {
        case .after(let delay):
            if time.now - switched >= delay { fake.resumeInOtherHeadphones() }
        case .afterAStall:
            if rounds == 19 { time.advance(by: .seconds(10)) }
            if rounds == 21 { fake.resumeInOtherHeadphones() }
        case .again where fake.calls == [.start(signature: firstLoop, mode: .alone)]:
            if rounds == 4 { fake.switchHeadphones() }
            if rounds == 2 || rounds == 6 { fake.resumeInOtherHeadphones() }
        case .betweenTwoCalls, .twice, .again, .forAMomentAfterStop: break
        }
        await Task.yield()
    }

    func start(signature: SignatureID, mode: ListeningMode) async throws {
        try await fake.start(signature: signature, mode: mode)
    }
    func stop() async { await fake.stop() }
    var isPlaying: Bool {
        get async {
            if case .betweenTwoCalls = comesBack { fake.resumeInOtherHeadphones() }
            return await fake.isPlaying
        }
    }
    func playingSignatures() async -> [SignatureID] {
        if case .forAMomentAfterStop = comesBack, fake.calls.last == .stop,
            state.withLock({ $0.rounds == 5 })
        {
            return [firstLoop]
        }
        guard let playing = fake.playing else { return [] }
        if case .twice = comesBack, state.withLock({ $0.switched != nil }) {
            return [playing, playing]
        }
        return [playing]
    }
    func unplugHeadphones() async { fake.stopByItself() }
    func switchHeadphones() async {
        state.withLock { $0.switched = time.now }
        fake.switchHeadphones()
        if case .twice = comesBack { fake.resumeInOtherHeadphones() }
    }
}

private func violations(_ comesBack: HeadphonesRig.Return) async -> [Violation] {
    await StudySoundPlayerConformance.run {
        let rig = HeadphonesRig(comesBack)
        return (rig: rig, time: rig.forSuite)
    }
}

@Test func aLoopMayComeBackWithinTwoSeconds() async {
    #expect(await violations(.after(.milliseconds(100))) == [])
    #expect(await violations(.after(.seconds(2))) == [])
    #expect(await violations(.betweenTwoCalls) == [])
    #expect(await violations(.afterAStall) == [])
}

@Test func aLoopThatComesBackLateOrTwiceIsCaught() async {
    for comesBack in [HeadphonesRig.Return.after(.seconds(3)), .after(.seconds(4)), .twice] {
        let found = await violations(comesBack)
        #expect(!found.isEmpty, "\(comesBack)")
        #expect(found.allSatisfy { $0.rule == "player.otherHeadphones" }, "\(found)")
    }
}

@Test func aLoopThatComesBackAgainIsCaught() async {
    let found = await violations(.again)
    #expect(found.map(\.rule) == ["player.otherHeadphones"], "\(found)")
    #expect(found.first?.detail.contains("only once") == true, "\(found)")
}

@Test func aLoopHeardAtASingleLookAfterStopIsCaught() async {
    let found = await violations(.forAMomentAfterStop)
    #expect(found.map(\.rule) == ["player.otherHeadphones"], "\(found)")
    #expect(found.first?.detail.contains("and stop, after 0.5 s") == true, "\(found)")
}

// MARK: Making and cleaning up

@Test(.timeLimit(.minutes(1))) func aSlowStartIsAllowed() async {
    // Longer than the 3 s limit for other calls.
    let found = await StudySoundPlayerConformance.run {
        try await Task.sleep(for: .seconds(4))
        return FakeStudySoundRig()
    }
    #expect(found == [])
}

/// Never hears anything, so that the suites give up on many groups while something is playing.
private struct DeafRig: AudioConformanceRig {
    let fake: FakeNightAudioEngine
    let check: FakeHearingCheck
    init(_ time: SetTime) {
        fake = FakeNightAudioEngine()
        check = FakeHearingCheck(risingBy: 4, engine: fake, now: { time.now })
    }
    var engine: any NightAudioEngine { fake }
    var hearingCheck: any HearingCheck { check }
    func soundingCue() async -> SoundingSound? { nil }
    func noiseLevel() async -> DBFS? { fake.noiseLevel }
    func passAudioTime(_ seconds: Double) async { fake.passAudioTime(seconds) }
    func denyMicrophone() async { fake.denyMicrophone() }
    func soundingHearingCheck() async -> SoundingSound? { nil }
    func notifyRouteWithoutChange() async {}
    func changeOutputDevice() async { fake.send(.routeChanged) }
    func beginInterruption() async { fake.send(.interruptionBegan) }
    func endInterruption() async { fake.send(.interruptionEnded) }
    func feedMicrophone(_ input: MicrophoneInput) async {}
}

/// Fails to start its second sound, and leaves the first one playing.
private struct StubbornPlayerRig: StudySoundRig, StudySoundPlayer {
    let fake = FakeStudySoundPlayer()
    var player: any StudySoundPlayer { self }
    func start(signature: SignatureID, mode: ListeningMode) async throws {
        if fake.playing != nil { throw Refused() }
        try await fake.start(signature: signature, mode: mode)
    }
    func stop() async { await fake.stop() }
    var isPlaying: Bool { get async { await fake.isPlaying } }
    func playingSignatures() async -> [SignatureID] { fake.playing.map { [$0] } ?? [] }
    func unplugHeadphones() async { fake.stopByItself() }
    func switchHeadphones() async { fake.switchHeadphones() }
}

private actor Made<Rig: Sendable> {
    var rigs: [Rig] = []
    func add(_ rig: Rig) -> Rig {
        rigs.append(rig)
        return rig
    }
}

@Test func everyGroupCleansUpAlsoAfterAFailure() async {
    let time = SetTime()
    let forEngine = Made<DeafRig>()
    #expect(await !NightAudioEngineConformance.run { await forEngine.add(DeafRig(time)) }.isEmpty)
    let engineRigs = await forEngine.rigs
    #expect(!engineRigs.isEmpty)
    #expect(
        engineRigs.allSatisfy { $0.fake.calls.last == .endNight && $0.check.calls.last == .cancel })

    let forCheck = Made<DeafRig>()
    #expect(
        await !HearingCheckConformance.run(time: time.forSuite) {
            await forCheck.add(DeafRig(time))
        }.isEmpty)
    let checkRigs = await forCheck.rigs
    #expect(!checkRigs.isEmpty)
    #expect(checkRigs.allSatisfy { $0.check.calls.last == .cancel })

    let forPlayer = Made<StubbornPlayerRig>()
    #expect(
        await !StudySoundPlayerConformance.run { await forPlayer.add(StubbornPlayerRig()) }.isEmpty)
    let playerRigs = await forPlayer.rigs
    #expect(!playerRigs.isEmpty)
    #expect(playerRigs.allSatisfy { $0.fake.playing == nil && $0.fake.calls.last == .stop })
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
    let base: FakeAudioRig
    init(_ time: SetTime) { base = FakeAudioRig(now: { time.now }) }
    var engine: any NightAudioEngine { base.engine }
    var hearingCheck: any HearingCheck { base.hearingCheck }
    func soundingCue() async -> SoundingSound? { await base.soundingCue() }
    func noiseLevel() async -> DBFS? { await base.noiseLevel() }
    func passAudioTime(_ seconds: Double) async { await base.passAudioTime(seconds) }
    func denyMicrophone() async { await base.denyMicrophone() }
    func soundingHearingCheck() async -> SoundingSound? { await base.soundingHearingCheck() }
    func notifyRouteWithoutChange() async { await base.notifyRouteWithoutChange() }
    func changeOutputDevice() async { await hang() }
    func beginInterruption() async { await base.beginInterruption() }
    func endInterruption() async { await base.endInterruption() }
    func feedMicrophone(_ input: MicrophoneInput) async { await base.feedMicrophone(input) }
}

@Test(.timeLimit(.minutes(3))) func aCallThatNeverReturnsIsReportedAndLeftBehind() async {
    let clock = ContinuousClock()
    let began = clock.now
    async let store = SubjectStoreConformance.run { HangingStore() }
    let time = SetTime()
    async let check = HearingCheckConformance.run(time: time.forSuite) { HangingRig(time) }
    let (found, hearing) = await (store, check)
    #expect(found.map(\.rule) == ["subject.deleteAll"])
    #expect(hearing.map(\.rule) == ["hearing.stops", "hearing.routeCancels"])
    #expect(clock.now - began < .seconds(170))
}

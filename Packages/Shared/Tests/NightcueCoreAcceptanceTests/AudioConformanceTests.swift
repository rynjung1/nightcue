import Foundation
import NightcueCore
import NightcueTestSupport
import Testing

// Task 4. The fakes pass the audio suites, and each rig below has one planted fault that the suite
// must report under the right rule.

private func level(_ value: Double) -> DBFS { DBFS(value: value) }

@Test(.timeLimit(.minutes(1))) func fakesPassTheAudioSuites() async {
    #expect(await NightAudioEngineConformance.run { FakeAudioRig() } == [])
    #expect(await HearingCheckConformance.run { FakeAudioRig() } == [])
    #expect(await StudySoundPlayerConformance.run { FakeStudySoundRig() } == [])
}

// MARK: Night engine

private enum EngineFault: CaseIterable {
    case doesNotClamp, soundingCueStaysLoud, returnsOldCeiling, goesBelowTheFloor
    case acceptsNegativeReduction, acceptsBadCue, acceptsBadCeiling, playsWithoutANight
    case restartsANight, checksValuesFirst, reportsBeforeStopping, playsAfterRouteChange
    case playsDuringInterruption, startsWithAStaleCheck, sharesOneStream, neverFinishesStreams
    case sendsInfiniteSilence, ignoresStopCues

    var rule: String {
        switch self {
        case .doesNotClamp: "engine.clamp"
        case .soundingCueStaysLoud: "engine.soundingCueDrops"
        case .returnsOldCeiling: "engine.lowerCeiling"
        case .goesBelowTheFloor: "engine.floor"
        case .acceptsNegativeReduction: "engine.invalidReduction"
        case .acceptsBadCue, .acceptsBadCeiling: "engine.invalidLevel"
        case .playsWithoutANight: "engine.notRunning"
        case .restartsANight: "engine.alreadyRunning"
        case .checksValuesFirst: "engine.errorOrder"
        case .reportsBeforeStopping: "engine.stopBeforeReport"
        case .playsAfterRouteChange: "engine.routeBlocks"
        case .playsDuringInterruption: "engine.interruptionBlocks"
        case .startsWithAStaleCheck: "engine.hearingCheckNeeded"
        case .sharesOneStream: "engine.independentStreams"
        case .neverFinishesStreams: "engine.streamsFinish"
        case .sendsInfiniteSilence: "engine.micLevelRange"
        case .ignoresStopCues: "engine.stopCues"
        }
    }
}

/// Wraps the fake engine and is its own rig. `heard` replaces the level the probe reports.
private actor BrokenEngineRig: AudioConformanceRig {
    private final class Engine: NightAudioEngine {
        let fault: EngineFault
        let base: FakeNightAudioEngine
        let shared: AsyncStream<AudioEvent>
        let rig: @Sendable (DBFS?) async -> Void
        let routeChanged: @Sendable () async -> Bool

        init(
            fault: EngineFault, base: FakeNightAudioEngine,
            rig: @escaping @Sendable (DBFS?) async -> Void,
            routeChanged: @escaping @Sendable () async -> Bool
        ) {
            self.fault = fault
            self.base = base
            self.rig = rig
            self.routeChanged = routeChanged
            shared = base.events()
        }

        func beginNight(source: SoundSource, noiseLevel: DBFS, ceiling: DBFS) async throws {
            do {
                try await base.beginNight(source: source, noiseLevel: noiseLevel, ceiling: ceiling)
            } catch NightAudioError.invalidLevel where fault == .acceptsBadCeiling {
            } catch NightAudioError.alreadyRunning where fault == .restartsANight {
            } catch NightAudioError.hearingCheckNeeded where fault == .startsWithAStaleCheck {}
        }

        func play(signature: SignatureID, level: DBFS) async throws {
            if fault == .checksValuesFirst, !level.value.isFinite {
                throw NightAudioError.invalidLevel
            }
            do {
                try await base.play(signature: signature, level: level)
                await rig(fault == .doesNotClamp ? level : base.soundingLevel)
            } catch NightAudioError.invalidLevel where fault == .acceptsBadCue {
            } catch NightAudioError.notRunning where fault == .playsWithoutANight {
            } catch NightAudioError.cuesBlocked {
                let wasRoute = await routeChanged()
                let ignored =
                    wasRoute ? EngineFault.playsAfterRouteChange : .playsDuringInterruption
                guard fault == ignored else { throw NightAudioError.cuesBlocked }
                await rig(level)
            }
        }

        func lowerCeiling(byDecibels decibels: Double) async throws -> DBFS {
            let before = base.ceiling
            do {
                let after = try await base.lowerCeiling(byDecibels: decibels)
                if fault != .soundingCueStaysLoud { await rig(base.soundingLevel) }
                guard let before else { return after }
                if fault == .returnsOldCeiling { return before }
                if fault == .goesBelowTheFloor { return DBFS(value: before.value - decibels) }
                return after
            } catch NightAudioError.invalidCeilingReduction where fault == .acceptsNegativeReduction
            {
                return before ?? DBFS(value: -160)
            }
        }

        func stopCues() async {
            await base.stopCues()
            if fault != .ignoresStopCues { await rig(nil) }
        }

        func endNight() async {
            await base.endNight()
            await rig(nil)
        }

        func events() -> AsyncStream<AudioEvent> {
            switch fault {
            case .sharesOneStream: shared
            case .neverFinishesStreams: AsyncStream { _ in }
            default: base.events()
            }
        }

        func micLevels() -> AsyncStream<MicLevelSample> { base.micLevels() }
    }

    nonisolated let engine: any NightAudioEngine
    nonisolated let hearingCheck: any HearingCheck
    private let fault: EngineFault
    private let base: FakeNightAudioEngine
    private var sounding: DBFS?
    private var routeChanged = false

    init(fault: EngineFault) {
        let base = FakeNightAudioEngine()
        self.fault = fault
        self.base = base
        hearingCheck = FakeHearingCheck(levelWhenHeard: DBFS(value: -40), engine: base)
        let box = WeakRig()
        engine = Engine(
            fault: fault, base: base, rig: { await box.rig?.set($0) },
            routeChanged: { await box.rig?.routeChanged ?? false })
        box.rig = self
    }

    private func set(_ level: DBFS?) { sounding = level }

    func soundingCueLevel() async -> DBFS? { sounding }

    func changeOutputDevice() async {
        routeChanged = true
        if fault != .reportsBeforeStopping { sounding = nil }
        base.send(.routeChanged)
    }

    func beginInterruption() async {
        if fault != .reportsBeforeStopping { sounding = nil }
        base.send(.interruptionBegan)
    }

    func endInterruption() async { base.send(.interruptionEnded) }

    func feedSilenceToMicrophone() async {
        let silence = fault == .sendsInfiniteSilence ? -Double.infinity : -160
        base.send(
            MicLevelSample(
                time: Date(timeIntervalSince1970: 0), rms: DBFS(value: silence), cuePlaying: false))
    }
}

/// Lets the engine reach its rig, which doesn't exist yet when the engine is made. Written once,
/// before the rig is shared.
private final class WeakRig: @unchecked Sendable {
    weak var rig: BrokenEngineRig?
}

@Test(.timeLimit(.minutes(1)), arguments: EngineFault.allCases)
private func engineSuiteCatches(_ fault: EngineFault) async {
    let found = await NightAudioEngineConformance.run { BrokenEngineRig(fault: fault) }
    #expect(found.map(\.rule).contains(fault.rule), "\(fault): \(found)")
}

// MARK: Hearing check

private enum HearingFault: CaseIterable {
    case answersWithoutACheck, answersTwice, survivesCancel, survivesRouteChange
    case survivesInterruption, startsDuringInterruption, returnsNaN, returnsTooLoud

    var rule: String {
        switch self {
        case .answersWithoutACheck: "hearing.notRunning"
        case .answersTwice: "hearing.oncePerCheck"
        case .survivesCancel: "hearing.cancel"
        case .survivesRouteChange: "hearing.routeCancels"
        case .survivesInterruption: "hearing.interruptionCancels"
        case .startsDuringInterruption: "hearing.interrupted"
        case .returnsNaN, .returnsTooLoud: "hearing.levelRange"
        }
    }
}

private actor BrokenHearingRig: AudioConformanceRig, HearingCheck {
    private enum Last { case nothing, began, heard, cancelled, routeChanged, interrupted }

    nonisolated let engine: any NightAudioEngine
    nonisolated var hearingCheck: any HearingCheck { self }
    private let fake: FakeNightAudioEngine
    private let base: FakeHearingCheck
    private let fault: HearingFault
    private var last = Last.nothing

    init(fault: HearingFault) {
        let fake = FakeNightAudioEngine()
        self.fault = fault
        self.fake = fake
        engine = fake
        let level: Double =
            switch fault {
            case .returnsNaN: .nan
            case .returnsTooLoud: 3
            default: -40
            }
        base = FakeHearingCheck(levelWhenHeard: DBFS(value: level), engine: fake)
    }

    func begin(signature: SignatureID, source: SoundSource) async throws {
        do {
            try await base.begin(signature: signature, source: source)
        } catch HearingCheckError.interrupted where fault == .startsDuringInterruption {}
        last = .began
    }

    func heard() async throws -> DBFS {
        let before = last
        last = .heard
        do {
            return try await base.heard()
        } catch HearingCheckError.notRunning {
            switch (fault, before) {
            case (.answersWithoutACheck, .nothing), (.answersTwice, .heard),
                (.survivesCancel, .cancelled), (.survivesRouteChange, .routeChanged),
                (.survivesInterruption, .interrupted):
                return DBFS(value: -40)
            default: throw HearingCheckError.notRunning
            }
        }
    }

    func cancel() async {
        await base.cancel()
        last = .cancelled
    }

    func soundingCueLevel() async -> DBFS? { fake.soundingLevel }
    func changeOutputDevice() async {
        fake.send(.routeChanged)
        last = .routeChanged
    }
    func beginInterruption() async {
        fake.send(.interruptionBegan)
        last = .interrupted
    }
    func endInterruption() async { fake.send(.interruptionEnded) }
    func feedSilenceToMicrophone() async {}
}

@Test(.timeLimit(.minutes(1)), arguments: HearingFault.allCases)
private func hearingSuiteCatches(_ fault: HearingFault) async {
    let found = await HearingCheckConformance.run { BrokenHearingRig(fault: fault) }
    #expect(found.map(\.rule).contains(fault.rule), "\(fault): \(found)")
}

// MARK: Study player

private struct BrokenPlayerRig: StudySoundRig, StudySoundPlayer {
    enum Fault: CaseIterable {
        case neverStarts, neverStops
        var rule: String { self == .neverStarts ? "player.start" : "player.stop" }
    }
    let fault: Fault
    let base = FakeStudySoundPlayer()
    var player: any StudySoundPlayer { self }

    func start(signature: SignatureID, mode: ListeningMode) async throws {
        if fault != .neverStarts { try await base.start(signature: signature, mode: mode) }
    }
    func stop() async { if fault != .neverStops { await base.stop() } }
    func playingSignature() async -> SignatureID? { base.playing }
}

@Test(arguments: BrokenPlayerRig.Fault.allCases)
private func playerSuiteCatches(_ fault: BrokenPlayerRig.Fault) async {
    let found = await StudySoundPlayerConformance.run { BrokenPlayerRig(fault: fault) }
    #expect(found.map(\.rule).contains(fault.rule), "\(fault): \(found)")
}

// MARK: The fakes, for CCR-5 and a case the task 3b review found untested

@Test func aRouteChangeDuringANightRefusesTheNextNight() async throws {
    let engine = FakeNightAudioEngine()
    try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
    engine.send(.routeChanged)
    await engine.endNight()
    await #expect(throws: NightAudioError.hearingCheckNeeded) {
        try await engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
    }
}

@Test func aHearingCheckCannotStartDuringAnInterruption() async throws {
    let engine = FakeNightAudioEngine()
    let hearing = FakeHearingCheck(levelWhenHeard: level(-40), engine: engine)
    let signature = SignatureID(rawValue: "sig-01")
    engine.send(.interruptionBegan)
    await #expect(throws: HearingCheckError.interrupted) {
        try await hearing.begin(signature: signature, source: .earbuds)
    }
    engine.send(.interruptionEnded)
    await #expect(throws: HearingCheckError.notRunning) { try await hearing.heard() }
    try await hearing.begin(signature: signature, source: .earbuds)
    #expect(try await hearing.heard() == level(-40))
}

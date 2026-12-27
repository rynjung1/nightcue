import Foundation
import NightcueCore
@testable import NightcueTestSupport
import Testing

// Task 4. The fakes pass the audio suites, and each rig below has one planted fault that the suite
// must report under the right rule. The hearing faults run in a set time; `fakesPassTheAudioSuites`,
// `aCheckThatStartsAtZeroGainPasses` and `hearingSuiteCatchesInRealTime` keep the suite's real time covered.
// Task 19 adds the noise's level, interruptions, the end of a cue and a forbidden microphone. Task 30 adds an
// output that changes and changes back.

private func level(_ value: Double) -> DBFS { DBFS(value: value) }
private let firstSound = SignatureID(rawValue: "sig-01")

@Test(.timeLimit(.minutes(2))) func fakesPassTheAudioSuites() async {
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
    case sendsInfiniteSilence, ignoresStopCues, resumesAfterAnInterruption
    case refusedRestartStopsTheCue, refusedRestartUnblocksCues, refusedRestartClosesStreams
    case alwaysPlaysTheFirstSound, sendsSamplesAboveZero, reactsToRouteNotifications
    case neverPlaysNoise, noiseSurvivesARouteChange, noiseSurvivesTheNight, noiseReturnsOnReconnect
    case noiseIsNotLimited, noiseIsLouderThanAsked, noiseSurvivesAnInterruption
    case noiseReturnsAfterAnInterruption, noiseStartsDuringAnInterruption
    case microphoneStaysOffAfterAnInterruption
    case startsWithoutMicrophone, playsNoiseWithoutMicrophone
    case cueNeverEnds, cueEndsTooLate, cueComesBack, noiseEndsWithTheCue
    case noiseStaysMutedAfterACall, cuePlayingStaysTrue, refusedRestartChangesTheNoise
    case refusedMicrophoneClosesStreams
    case missesARouteChangeDuringACall, noiseRisesAfterACue, noiseIsNotLimitedOnASpeaker
    case missesAChangeDuringACallBeforeTheNight, microphoneStaysOffAfterAChangeDuringACall
    case remembersAChangeFromBeforeTheCheck
    case forgetsAChangeThatIsUndone, forgetsAnUndoneChangeOfTheLastNight
    case forgetsAnUndoneChangeDuringACall

    var rule: String {
        switch self {
        case .doesNotClamp: "engine.clamp"
        case .soundingCueStaysLoud: "engine.soundingCueDrops"
        case .returnsOldCeiling: "engine.lowerCeiling"
        case .goesBelowTheFloor: "engine.floor"
        case .acceptsNegativeReduction: "engine.invalidReduction"
        case .acceptsBadCue, .acceptsBadCeiling: "engine.invalidLevel"
        case .refusedRestartStopsTheCue, .refusedRestartUnblocksCues,
            .refusedRestartChangesTheNoise:
            "engine.alreadyRunning"
        case .refusedRestartClosesStreams, .refusedMicrophoneClosesStreams:
            "engine.streamsStayOpen"
        case .cuePlayingStaysTrue: "engine.cuePlaying"
        case .alwaysPlaysTheFirstSound: "engine.signature"
        case .neverPlaysNoise, .noiseSurvivesARouteChange, .noiseSurvivesTheNight,
            .noiseReturnsOnReconnect, .noiseSurvivesAnInterruption,
            .noiseReturnsAfterAnInterruption, .noiseStartsDuringAnInterruption,
            .noiseStaysMutedAfterACall:
            "engine.noise"
        case .noiseIsNotLimited, .noiseIsLouderThanAsked, .noiseIsNotLimitedOnASpeaker:
            "engine.noiseLevel"
        case .microphoneStaysOffAfterAnInterruption, .microphoneStaysOffAfterAChangeDuringACall:
            "engine.micAfterInterruption"
        case .startsWithoutMicrophone, .playsNoiseWithoutMicrophone: "engine.microphone"
        case .cueNeverEnds, .cueEndsTooLate, .cueComesBack, .noiseEndsWithTheCue,
            .noiseRisesAfterACue:
            "engine.cueEnds"
        case .reactsToRouteNotifications: "engine.ignoresRouteNotifications"
        case .playsWithoutANight: "engine.notRunning"
        case .restartsANight: "engine.alreadyRunning"
        case .checksValuesFirst: "engine.errorOrder"
        case .reportsBeforeStopping: "engine.stopBeforeReport"
        case .playsAfterRouteChange, .missesARouteChangeDuringACall: "engine.routeBlocks"
        case .playsDuringInterruption, .resumesAfterAnInterruption: "engine.interruptionBlocks"
        case .startsWithAStaleCheck, .missesAChangeDuringACallBeforeTheNight,
            .remembersAChangeFromBeforeTheCheck, .forgetsAChangeThatIsUndone,
            .forgetsAnUndoneChangeOfTheLastNight, .forgetsAnUndoneChangeDuringACall:
            "engine.hearingCheckNeeded"
        case .sharesOneStream: "engine.independentStreams"
        case .neverFinishesStreams: "engine.streamsFinish"
        case .sendsInfiniteSilence, .sendsSamplesAboveZero: "engine.micLevelRange"
        case .ignoresStopCues: "engine.stopCues"
        }
    }
}

/// Wraps the fake engine and is its own rig. `sounding` is what the probe reports.
private actor BrokenEngineRig: AudioConformanceRig {
    private final class Engine: NightAudioEngine {
        let fault: EngineFault
        let base: FakeNightAudioEngine
        let shared: AsyncStream<AudioEvent>
        let streams = StreamBox()
        let rig: RigBox

        init(
            fault: EngineFault, base: FakeNightAudioEngine, rig: RigBox
        ) {
            self.fault = fault
            self.base = base
            self.rig = rig

            shared = base.events()
        }

        func beginNight(source: SoundSource, noiseLevel: DBFS, ceiling: DBFS) async throws {
            do {
                try await base.beginNight(source: source, noiseLevel: noiseLevel, ceiling: ceiling)
                await rig.rig?.startNoise(noiseLevel.value)
                if fault == .noiseIsNotLimitedOnASpeaker, source != .earbuds {
                    await rig.rig?.setNoise(noiseLevel.value)
                }
            } catch is FakeNightAudioEngine.MicrophoneDenied {
                if fault == .startsWithoutMicrophone { return }
                if fault == .refusedMicrophoneClosesStreams { streams.finish() }
                if fault == .playsNoiseWithoutMicrophone {
                    await rig.rig?.startNoise(noiseLevel.value)
                }
                throw FakeNightAudioEngine.MicrophoneDenied()
            } catch NightAudioError.invalidLevel where fault == .acceptsBadCeiling {
            } catch NightAudioError.alreadyRunning {
                switch fault {
                case .restartsANight: return
                case .refusedRestartStopsTheCue: await rig.rig?.set(nil)
                case .refusedRestartUnblocksCues: await rig.rig?.unblock()
                case .refusedRestartClosesStreams: streams.finish()
                case .refusedRestartChangesTheNoise: await rig.rig?.startNoise(noiseLevel.value)
                default: break
                }
                throw NightAudioError.alreadyRunning
            } catch NightAudioError.hearingCheckNeeded where fault == .startsWithAStaleCheck {
            } catch NightAudioError.hearingCheckNeeded {
                guard await rig.rig?.takesTheOldOutputForUnchanged ?? false else {
                    throw NightAudioError.hearingCheckNeeded
                }
            }
        }

        func play(signature: SignatureID, level: DBFS) async throws {
            if fault == .checksValuesFirst, !level.value.isFinite {
                throw NightAudioError.invalidLevel
            }
            if fault == .remembersAChangeFromBeforeTheCheck,
                await rig.rig?.changedInACallBeforeTheNight ?? false
            {
                throw NightAudioError.cuesBlocked
            }
            do {
                try await base.play(signature: signature, level: level)
                let played = fault == .alwaysPlaysTheFirstSound ? firstSound : signature
                let actual = fault == .doesNotClamp ? level : base.soundingLevel ?? level
                await rig.rig?.set(SoundingSound(signature: played, level: actual))
            } catch NightAudioError.invalidLevel where fault == .acceptsBadCue {
            } catch NightAudioError.notRunning where fault == .playsWithoutANight {
            } catch NightAudioError.cuesBlocked {
                let wasRoute = await rig.rig?.routeChanged ?? false
                let unblocked = await rig.rig?.unblocked ?? false
                let ignored =
                    wasRoute ? EngineFault.playsAfterRouteChange : .playsDuringInterruption
                guard fault == ignored || unblocked else { throw NightAudioError.cuesBlocked }
                await rig.rig?.set(SoundingSound(signature: signature, level: level))
            }
        }

        func lowerCeiling(byDecibels decibels: Double) async throws -> DBFS {
            let before = base.ceiling
            do {
                let after = try await base.lowerCeiling(byDecibels: decibels)
                if fault != .soundingCueStaysLoud { await rig.rig?.drop(to: base.soundingLevel) }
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
            if fault != .ignoresStopCues { await rig.rig?.set(nil) }
        }

        func endNight() async {
            await base.endNight()
            await rig.rig?.set(nil)
            if fault != .noiseSurvivesTheNight { await rig.rig?.stopNoise() }
        }

        func events() -> AsyncStream<AudioEvent> {
            switch fault {
            case .sharesOneStream: shared
            case .neverFinishesStreams: AsyncStream { _ in }
            case .refusedRestartClosesStreams, .refusedMicrophoneClosesStreams:
                streams.follow(base.events())
            default: base.events()
            }
        }

        func micLevels() -> AsyncStream<MicLevelSample> { base.micLevels() }
    }

    nonisolated let engine: any NightAudioEngine
    nonisolated let hearingCheck: any HearingCheck
    private let fault: EngineFault
    private let base: FakeNightAudioEngine
    private var sounding: SoundingSound?
    private var beforeInterruption: SoundingSound?
    private(set) var routeChanged = false
    private(set) var unblocked = false
    private var noise: Double?
    private var hadACall = false
    private var isInterrupted = false
    private var changedDuringACall = false
    private(set) var changedInACallBeforeTheNight = false
    private var lastCue: SoundingSound?
    private var cueAge = 0.0
    private var changesBeforeANight = 0
    private var changesInANight = 0
    private var changesInACall = 0
    /// Only compares the output with that of the check. Every second change goes back to it.
    var takesTheOldOutputForUnchanged: Bool {
        switch fault {
        case .forgetsAChangeThatIsUndone:
            changesInANight == 0 && changesInACall == 0
                && changesBeforeANight.isMultiple(of: 2)
        case .forgetsAnUndoneChangeOfTheLastNight:
            changesBeforeANight == 0 && changesInANight.isMultiple(of: 2)
        case .forgetsAnUndoneChangeDuringACall:
            changesInANight == 0 && changesBeforeANight == changesInACall
                && changesInACall.isMultiple(of: 2)
        default: false
        }
    }

    init(fault: EngineFault) {
        let base = FakeNightAudioEngine()
        self.fault = fault
        self.base = base
        hearingCheck = FakeHearingCheck(levelWhenHeard: DBFS(value: -40), engine: base)
        let box = RigBox()
        engine = Engine(fault: fault, base: base, rig: box)
        box.rig = self
    }

    func set(_ sound: SoundingSound?) {
        sounding = sound
        lastCue = sound
        cueAge = 0
    }
    func drop(to level: DBFS?) { if let level { sounding?.level = level } }
    func unblock() { unblocked = true }
    func stopNoise() { noise = nil }
    func setNoise(_ level: Double) { noise = level }
    func startNoise(_ asked: Double) {
        if isInterrupted, fault != .noiseStartsDuringAnInterruption { return }
        switch fault {
        case .neverPlaysNoise: noise = nil
        case .noiseIsNotLimited: noise = asked
        case .noiseStaysMutedAfterACall where hadACall: noise = -160
        case .noiseIsLouderThanAsked: noise = min(asked + 5, -30)
        default: noise = min(asked, -30)
        }
    }
    func noiseLevel() async -> DBFS? { noise.map { DBFS(value: $0) } }
    func denyMicrophone() async { base.denyMicrophone() }

    func passAudioTime(_ seconds: Double) async {
        base.passAudioTime(seconds)
        cueAge += seconds
        guard lastCue != nil, cueAge >= 5 else { return }
        switch fault {
        case .cueNeverEnds: break
        case .cueEndsTooLate: if cueAge > 6 { sounding = nil }
        case .cueComesBack: sounding = cueAge > 7 ? lastCue : nil
        case .noiseEndsWithTheCue: (sounding, noise) = (nil, nil)
        case .noiseRisesAfterACue: (sounding, noise) = (nil, -30)
        default: sounding = nil
        }
    }

    func soundingCue() async -> SoundingSound? { sounding }
    func soundingHearingCheck() async -> SoundingSound? { nil }

    func notifyRouteWithoutChange() async {
        if fault == .reactsToRouteNotifications { await changeOutputDevice() }
    }

    func changeOutputDevice() async {
        if base.ceiling == nil { changesBeforeANight += 1 } else { changesInANight += 1 }
        if isInterrupted { changesInACall += 1 }
        if fault == .missesARouteChangeDuringACall, isInterrupted { return }
        if fault == .missesAChangeDuringACallBeforeTheNight, isInterrupted, base.ceiling == nil {
            return
        }
        if isInterrupted {
            changedDuringACall = true
            if base.ceiling == nil { changedInACallBeforeTheNight = true }
        }
        let isReconnect = routeChanged && !hadACall && base.ceiling != nil
        routeChanged = true
        if fault != .reportsBeforeStopping { sounding = nil }
        if fault != .noiseSurvivesARouteChange { noise = nil }
        if fault == .noiseReturnsOnReconnect, isReconnect { noise = -50 }
        base.send(.routeChanged)
    }

    func beginInterruption() async {
        hadACall = true
        isInterrupted = true
        beforeInterruption = sounding
        if fault != .noiseSurvivesAnInterruption { noise = nil }
        if fault != .reportsBeforeStopping { sounding = nil }
        base.send(.interruptionBegan)
    }

    func endInterruption() async {
        isInterrupted = false
        if fault == .resumesAfterAnInterruption { sounding = beforeInterruption }
        if fault == .noiseReturnsAfterAnInterruption, base.ceiling != nil { noise = -50 }
        base.send(.interruptionEnded)
    }

    func feedMicrophone(_ input: MicrophoneInput) async {
        if fault == .microphoneStaysOffAfterAnInterruption, hadACall { return }
        if fault == .microphoneStaysOffAfterAChangeDuringACall, changedDuringACall { return }
        let value: Double =
            switch input {
            case .silence: fault == .sendsInfiniteSilence ? -.infinity : -160
            case .fullScale: fault == .sendsSamplesAboveZero ? 3 : 0
            }
        base.send(
            MicLevelSample(
                time: Date(timeIntervalSince1970: 0), rms: DBFS(value: value),
                cuePlaying: fault == .cuePlayingStaysTrue ? lastCue != nil : sounding != nil))
    }
}

/// Lets the engine reach its rig, which doesn't exist yet when the engine is made. Written once,
/// before the rig is shared.
private final class RigBox: @unchecked Sendable {
    weak var rig: BrokenEngineRig?
}

/// Streams that can be finished while the fake engine's night goes on. The lock guards the list.
private final class StreamBox: @unchecked Sendable {
    private let lock = NSLock()
    private var open: [AsyncStream<AudioEvent>.Continuation] = []

    func follow(_ source: AsyncStream<AudioEvent>) -> AsyncStream<AudioEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: AudioEvent.self)
        lock.withLock { open.append(continuation) }
        Task {
            for await event in source { continuation.yield(event) }
            continuation.finish()
        }
        return stream
    }
    func finish() { lock.withLock { for stream in open { stream.finish() } } }
}

// Task 28. A rig that feeds samples in while nothing captures would hide a microphone that stays off.
@Test(.timeLimit(.minutes(1))) func theFakeRigFeedsOnlyACapturingEngine() async throws {
    let rig = FakeAudioRig()
    let mic = rig.engine.micLevels()
    await rig.feedMicrophone(.fullScale)
    try await rig.engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
    await rig.feedMicrophone(.silence)
    await rig.beginInterruption()
    await rig.feedMicrophone(.fullScale)
    await rig.endInterruption()
    await rig.feedMicrophone(.silence)
    await rig.engine.endNight()
    // The end of a night finishes its streams, so only a new one could get a sample now.
    let later = rig.engine.micLevels()
    await rig.feedMicrophone(.fullScale)
    try await rig.engine.beginNight(source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
    await rig.engine.endNight()
    var heard: [Double] = []
    for await sample in mic { heard.append(sample.rms.value) }
    #expect(heard == [-160, -160])
    for await sample in later { Issue.record("heard \(sample) after the night") }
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
    case returnsAnotherLevel, playsTheWrongSound, soundsAfterHeard, soundsAfterCancel
    case soundsAfterRouteChange, soundsAfterInterruption, returnsALittleMore
    case startsLoud, restartsWhereItWas, risesTooFast, neverRises
    case risesALittleTooFast, risesFastFromFarBelow, risesTooFastAfterSilence
    case stallsBelowTheFloor, staysSilentTooLong, speedsUpLater
    case risesPastTheTop, neverEnds, endsTooLate, answersAfterItEnded

    var rule: String {
        switch self {
        case .answersWithoutACheck: "hearing.notRunning"
        case .answersTwice: "hearing.oncePerCheck"
        case .survivesCancel: "hearing.cancel"
        case .survivesRouteChange: "hearing.routeCancels"
        case .survivesInterruption: "hearing.interruptionCancels"
        case .startsDuringInterruption: "hearing.interrupted"
        case .returnsNaN, .returnsTooLoud: "hearing.levelRange"
        case .returnsAnotherLevel, .returnsALittleMore: "hearing.level"
        case .startsLoud, .restartsWhereItWas, .risesTooFast, .risesALittleTooFast,
            .risesFastFromFarBelow, .risesTooFastAfterSilence, .stallsBelowTheFloor,
            .staysSilentTooLong, .speedsUpLater, .neverRises:
            "hearing.fadesIn"
        case .playsTheWrongSound: "hearing.signature"
        case .risesPastTheTop: "hearing.top"
        case .neverEnds, .endsTooLate, .answersAfterItEnded: "hearing.endsByItself"
        case .soundsAfterHeard, .soundsAfterCancel, .soundsAfterRouteChange,
            .soundsAfterInterruption:
            "hearing.stops"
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
    private var sounding: SignatureID?
    private var beganAt: ContinuousClock.Instant?
    private let time: SuiteTime

    init(fault: HearingFault, time: SuiteTime) {
        self.time = time
        let fake = FakeNightAudioEngine()
        self.fault = fault
        self.fake = fake
        engine = fake
        base = FakeHearingCheck(levelWhenHeard: DBFS(value: -40), engine: fake)
    }

    func begin(signature: SignatureID, source: SoundSource) async throws {
        sounding = nil
        do {
            try await base.begin(signature: signature, source: source)
        } catch HearingCheckError.interrupted where fault == .startsDuringInterruption {}
        sounding = fault == .playsTheWrongSound ? firstSound : signature
        if beganAt == nil || fault != .restartsWhereItWas { beganAt = time.now() }
        last = .began
    }

    private var seconds: Double {
        beganAt.map { (time.now() - $0) / .seconds(1) } ?? 0
    }

    /// With nobody answering, it reaches -20 after 15 s and ends 5 s later.
    private var hasEnded: Bool {
        switch fault {
        case .risesPastTheTop, .neverEnds: false
        case .endsTooLate: seconds > 28
        default: seconds > 20
        }
    }

    /// Rises from -80 by 4 dB per second up to -20, unless the fault says otherwise.
    private func risen() -> Double {
        return switch fault {
        case .startsLoud: min(-5 + 4 * seconds, 0)
        case .risesTooFast: min(-80 + 20 * seconds, 0)
        case .risesALittleTooFast: min(-80 + 8 * seconds, 0)
        case .risesFastFromFarBelow: min(-100 + 15 * seconds, 0)
        case .risesTooFastAfterSilence: seconds < 0.8 ? -160 : min(-80 + 8 * (seconds - 0.8), 0)
        case .stallsBelowTheFloor: seconds < 0.15 ? -160 : -90
        case .staysSilentTooLong: seconds < 2 ? -160 : min(-80 + 4 * (seconds - 2), 0)
        case .speedsUpLater: min(-80 + 4 * seconds + 6 * max(seconds - 5, 0), 0)
        case .neverRises: -80
        case .risesPastTheTop: min(-80 + 4 * seconds, 0)
        default: min(-80 + 4 * seconds, -20)
        }
    }

    func heard() async throws -> DBFS {
        let level = risen()
        if hasEnded, fault != .answersAfterItEnded { await base.cancel() }
        let before = last
        last = .heard
        if fault != .soundsAfterHeard { sounding = nil }
        do {
            _ = try await base.heard()
            return switch fault {
            case .returnsNaN: DBFS(value: .nan)
            case .returnsTooLoud: DBFS(value: 3)
            case .returnsAnotherLevel: DBFS(value: level + 10)
            case .returnsALittleMore: DBFS(value: level + 2)
            default: DBFS(value: level)
            }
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
        if fault != .soundsAfterCancel { sounding = nil }
    }

    func soundingCue() async -> SoundingSound? { nil }
    func noiseLevel() async -> DBFS? { nil }
    func passAudioTime(_ seconds: Double) async {}
    func denyMicrophone() async {}
    func soundingHearingCheck() async -> SoundingSound? {
        guard let sounding, !(last == .began && hasEnded) else { return nil }
        return SoundingSound(signature: sounding, level: DBFS(value: risen()))
    }
    func notifyRouteWithoutChange() async {}
    func changeOutputDevice() async {
        fake.send(.routeChanged)
        last = .routeChanged
        if fault != .soundsAfterRouteChange { sounding = nil }
    }
    func beginInterruption() async {
        fake.send(.interruptionBegan)
        last = .interrupted
        if fault != .soundsAfterInterruption { sounding = nil }
    }
    func endInterruption() async { fake.send(.interruptionEnded) }
    func feedMicrophone(_ input: MicrophoneInput) async {}
}

@Test(.timeLimit(.minutes(2)), arguments: HearingFault.allCases)
private func hearingSuiteCatches(_ fault: HearingFault) async {
    let time = FakeTime(.now)
    let found = await HearingCheckConformance.run(time: time.forSuite) {
        BrokenHearingRig(fault: fault, time: time.forSuite)
    }
    #expect(found.map(\.rule).contains(fault.rule), "\(fault): \(found)")
}

/// Real checks are judged by the public `run`, on the real clock, so faults must show there too.
@Test(.timeLimit(.minutes(2)), arguments: [HearingFault.risesTooFast, .soundsAfterCancel])
private func hearingSuiteCatchesInRealTime(_ fault: HearingFault) async {
    let found = await HearingCheckConformance.run { BrokenHearingRig(fault: fault, time: .real) }
    #expect(found.map(\.rule).contains(fault.rule), "\(fault): \(found)")
}

/// A call that never answers is reported after 3 s, and soon after. A busy machine can delay one report, so
/// one in time out of three is enough; none may come early.
@Test(.timeLimit(.minutes(1))) func aHangingCallIsReportedAfterThreeSeconds() async {
    var fastest = Duration.seconds(1_000)
    for _ in 1...3 where fastest > .seconds(6) {
        let report = Report()
        let began = ContinuousClock.now
        _ = try? await report.run("test.hangs", "a call that hangs") {
            try await Task.sleep(for: .seconds(1_000))
        }
        let took = ContinuousClock.now - began
        #expect(report.violations.map(\.rule) == ["test.hangs"])
        #expect(took >= .milliseconds(2_900))
        fastest = min(fastest, took)
    }
    #expect(fastest <= .seconds(6))
}

/// A correct check that differs from the fake: its gain is 0 until the first tick, 150 ms in, and then it
/// rises from -80 by the full 5 dB per second, in steps of 0.25 dB. It ends as soon as it reaches -20.
private actor SilentStartRig: AudioConformanceRig, HearingCheck {
    nonisolated let engine: any NightAudioEngine
    nonisolated var hearingCheck: any HearingCheck { self }
    private let fake: FakeNightAudioEngine
    private let base: FakeHearingCheck
    private var beganAt = ContinuousClock.now

    init() {
        let fake = FakeNightAudioEngine()
        self.fake = fake
        engine = fake
        base = FakeHearingCheck(levelWhenHeard: level(-80), engine: fake)
    }

    private func risen() -> DBFS {
        let seconds = (ContinuousClock.now - beganAt) / .seconds(1) - 0.15
        guard seconds >= 0 else { return level(-160) }
        return level(min(-80 + (seconds / 0.05).rounded(.down) * 0.25, -20))
    }

    func begin(signature: SignatureID, source: SoundSource) async throws {
        try await base.begin(signature: signature, source: source)
        beganAt = .now
    }
    func heard() async throws -> DBFS {
        let level = risen()
        if level.value >= -20 { await base.cancel() }
        _ = try await base.heard()
        return level
    }
    func cancel() async { await base.cancel() }

    func soundingCue() async -> SoundingSound? { nil }
    func noiseLevel() async -> DBFS? { nil }
    func passAudioTime(_ seconds: Double) async {}
    func denyMicrophone() async {}
    func soundingHearingCheck() async -> SoundingSound? {
        let level = risen()
        guard level.value < -20 else { return nil }
        return base.sounding.map { SoundingSound(signature: $0.signature, level: level) }
    }
    func notifyRouteWithoutChange() async {}
    func changeOutputDevice() async { fake.send(.routeChanged) }
    func beginInterruption() async { fake.send(.interruptionBegan) }
    func endInterruption() async { fake.send(.interruptionEnded) }
    func feedMicrophone(_ input: MicrophoneInput) async {}
}

@Test(.timeLimit(.minutes(2))) func aCheckThatStartsAtZeroGainPasses() async {
    #expect(await HearingCheckConformance.run { SilentStartRig() } == [])
}

// MARK: Study player

private struct BrokenPlayerRig: StudySoundRig, StudySoundPlayer {
    enum Fault: CaseIterable {
        case neverStarts, neverStops, keepsTheOldLoop
        case alwaysSaysItPlays, neverSaysItPlays, saysItPlaysWithoutHeadphones,
            playsWithoutHeadphones
        case comesBackAfterStop, comesBackWithoutHeadphones, comesBackOverANewLoop,
            saysItPlaysWhileWaiting
        var rule: String {
            switch self {
            case .neverStarts, .keepsTheOldLoop: "player.start"
            case .neverStops: "player.stop"
            case .alwaysSaysItPlays, .neverSaysItPlays, .saysItPlaysWithoutHeadphones:
                "player.isPlaying"
            case .playsWithoutHeadphones: "player.headphones"
            case .comesBackAfterStop, .comesBackWithoutHeadphones, .comesBackOverANewLoop,
                .saysItPlaysWhileWaiting:
                "player.otherHeadphones"
            }
        }
    }
    /// What it does wrong; nil for a correct player.
    let fault: Fault?
    /// Whether the loop comes back after a switch of headphones. Both are allowed.
    var comesBack = true
    let base = FakeStudySoundPlayer()
    var player: any StudySoundPlayer { self }

    func start(signature: SignatureID, mode: ListeningMode) async throws {
        if fault != .neverStarts { try await base.start(signature: signature, mode: mode) }
    }
    func stop() async {
        // It forgets that a loop is still waiting.
        if fault == .comesBackAfterStop, base.playing == nil { return }
        if fault != .neverStops { await base.stop() }
    }
    var isPlaying: Bool {
        get async {
            switch fault {
            case .alwaysSaysItPlays: true
            case .neverSaysItPlays: false
            // It only knows about its own calls.
            case .saysItPlaysWithoutHeadphones, .saysItPlaysWhileWaiting:
                if case .start = base.calls.last { true } else { false }
            default: await base.isPlaying
            }
        }
    }
    func unplugHeadphones() async {
        if fault == .comesBackWithoutHeadphones, base.playing == nil { return }
        if fault != .playsWithoutHeadphones { base.stopByItself() }
    }
    func switchHeadphones() async {
        let before = base.playing
        base.switchHeadphones()
        guard comesBack, fault != .saysItPlaysWhileWaiting else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            if fault == .comesBackOverANewLoop, let before {
                try? await base.start(signature: before, mode: .alone)
            } else {
                base.resumeInOtherHeadphones()
            }
        }
    }
    func playingSignatures() async -> [SignatureID] {
        guard let playing = base.playing else { return [] }
        return fault == .keepsTheOldLoop && playing != firstSound
            ? [firstSound, playing] : [playing]
    }
}

@Test(arguments: BrokenPlayerRig.Fault.allCases)
private func playerSuiteCatches(_ fault: BrokenPlayerRig.Fault) async {
    let found = await StudySoundPlayerConformance.run { BrokenPlayerRig(fault: fault) }
    #expect(found.map(\.rule).contains(fault.rule), "\(fault): \(found)")
}

@Test(arguments: [true, false])
func playerSuiteAllowsBothWaysToDealWithOtherHeadphones(comesBack: Bool) async {
    let found = await StudySoundPlayerConformance.run {
        BrokenPlayerRig(fault: nil, comesBack: comesBack)
    }
    #expect(found.isEmpty, "\(found)")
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

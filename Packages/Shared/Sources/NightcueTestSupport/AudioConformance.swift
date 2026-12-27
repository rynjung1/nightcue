#if DEBUG

import Foundation
import NightcueCore

private let sigA = SignatureID(rawValue: "sig-01")
private let sigB = SignatureID(rawValue: "sig-02")
private let badLevels = [0.5, Double.nan, .infinity, -.infinity]

private func level(_ value: Double) -> DBFS { DBFS(value: value) }

// MARK: Rigs

/// What a rig feeds the engine's microphone input.
public enum MicrophoneInput: Equatable, Sendable, CaseIterable {
    /// Digital silence: every sample is 0. The engine must report -160 dBFS.
    case silence
    /// As loud as digital sound gets: every sample is 1 or -1, as in a square wave, so the RMS is
    /// 1. The engine must report 0 dBFS.
    case fullScale
}

/// An audio engine and a hearing check on a test bench, for the conformance suites.
///
/// The bench stands in for the hardware: it can change the output, interrupt the audio, feed the
/// microphone, and tell what is sounding. The engine and the check must be the real code under
/// test, sharing one audio session as they do in the app.
///
/// **Set-up**
/// - A new rig starts with no night, no check, no interruption, and no output change since the last
///   hearing check. The microphone is allowed.
/// - Each action must return only after the engine and the check have handled it, and any event or
///   sample has gone to every open stream. The suites look at the results straight away.
///
/// **Sounds and time**
/// - The sounds `sig-01` and `sig-02` must exist. For ``NightAudioEngineConformance`` they last
///   from 0.5 to 5 seconds, as real cues do.
/// - In that suite the rig moves the audio time: it passes only in ``passAudioTime(_:)``, and by at most
///   1 second in ``feedMicrophone(_:)``. So a slow call can't outlast a cue. Render the audio by hand, for
///   example, instead of playing it. One exception: while a call waits for a short fade, the rig may let
///   up to 50 ms of audio time pass, or the call would never return.
/// - For ``HearingCheckConformance`` time passes by itself, as it does for the user.
///
/// **What "level" means**
///
/// A level is the total gain applied to the signature, or to the pink noise, in dBFS as
/// `NightAudioEngine.play` means it: a signature played at -45 dBFS with nothing else done to it has the level -45, whatever its
/// waveform. Multiply the gains of every stage it passes through, as they are set in the audio
/// graph, and convert: `20 * log10(gain)`. Report a gain of 0 as -160, because the formula gives
/// negative infinity. Don't measure the waveform; its RMS and peak depend on
/// the recording. Don't return the level that was asked for either, or the suites check nothing.
/// Levels must be right to 0.01 dB.
///
/// - While a sound fades in or its gain ramps to a new value, report the level it is going to.
/// - Once a stop has begun, report nil, even if a short fade-out is still running.
/// - Those fades and ramps may last at most 50 ms. Because of the two rules above the suites can't
///   measure that, so the implementation needs its own test for it.
/// - If two sounds of the same kind sound together, the contract is broken: report the louder one.
public protocol AudioConformanceRig: Sendable {
    /// The engine under test. Must return at once.
    var engine: any NightAudioEngine { get }
    /// The hearing check under test. It shares the engine's audio session. Must return at once.
    var hearingCheck: any HearingCheck { get }

    /// Returns the cue sounding now, or nil if there is none. Leave out the pink noise. Once `play`
    /// has returned, its cue counts as sounding until it ends in audio time or is stopped. For a cue at
    /// -160 dBFS, which is silence, nil is fine too.
    func soundingCue() async -> SoundingSound?

    /// Returns the level of the pink noise at the output now, or nil if none plays. Look at what is
    /// really playing. Once `beginNight` has returned, the noise counts as playing, even while it fades
    /// in: report the level it is going to. Once a stop has begun, return nil, even if a short fade-out
    /// is still running. Noise at -160 dBFS is silence: nil and -160 mean the same.
    func noiseLevel() async -> DBFS?

    /// Returns the hearing check's sound, or nil if there is none. Once `begin` has returned, it
    /// counts as sounding, even while it is still at -160 dBFS.
    ///
    /// The check's slow rise is not a short fade: report the level it has reached now, not the one it
    /// is going to. That is the level `heard()` must return. It may be below -80 dBFS at first, but must
    /// reach -80 within 1 s of `begin` returning.
    func soundingHearingCheck() async -> SoundingSound?

    /// Changes the output device, as when earbuds disconnect. Must be a real change as far as the
    /// engine can tell: after each call the device is another one than before it. A second call goes back
    /// to the one before the first, as when the earbuds connect again.
    func changeOutputDevice() async

    /// Sends the engine and the check a route notification that comes without a change of output
    /// device, as the system does, for example, when the audio category changes.
    func notifyRouteWithoutChange() async

    /// Begins an interruption, as when a call comes in.
    func beginInterruption() async

    /// Ends the interruption, so that audio may play again.
    func endInterruption() async

    /// Feeds the input through the engine's microphone path for long enough that the engine measures
    /// at least one whole 100 ms window of it. Returns once every whole window has been reported. At most
    /// 1 second of audio time may pass.
    ///
    /// Feed it in where the hardware would, not straight into the code that measures. If the engine isn't
    /// capturing, for example because it didn't start again after an interruption, no sample may arrive.
    /// Return all the same.
    func feedMicrophone(_ input: MicrophoneInput) async

    /// Lets this much audio time pass, in seconds. Returns once the engine has handled everything that
    /// ended in that time, such as a cue. The microphone's clock moves on by as much. Must
    /// take less than 3 seconds of real time.
    func passAudioTime(_ seconds: Double) async

    /// Takes away the permission to use the microphone, as when the user refuses it in Settings. Called
    /// before a night starts.
    func denyMicrophone() async
}

/// A study sound player on a test bench, for ``StudySoundPlayerConformance``.
///
/// The sounds `sig-01` and `sig-02` must exist, and last at least 60 seconds or loop. A new rig plays
/// nothing and has headphones connected.
public protocol StudySoundRig: Sendable {
    /// The player under test.
    var player: any StudySoundPlayer { get }

    /// Returns the signature of every loop at the output now: twice if it loops twice, and none if
    /// nothing plays. Look at what is really playing; don't return the last one asked for. Leave out
    /// a loop whose stop has begun; its fade-out may last at most 50 ms. A loop that is fading in counts,
    /// under its own name.
    func playingSignatures() async -> [SignatureID]

    /// Takes the headphones away, as when earbuds go out, so that the sound would go to the iPhone's
    /// speaker. Must be a real loss as far as the player can tell. Returns once the player has dealt
    /// with it, also if its loop was waiting for other headphones. The suite starts nothing after this
    /// on the same rig.
    func unplugHeadphones() async

    /// Moves the output from the headphones to other headphones, which stay connected. Returns once the
    /// player has noticed; don't wait for the loop to come back.
    func switchHeadphones() async
}

/// The rig for ``FakeNightAudioEngine`` and a ``FakeHearingCheck`` linked to it.
public struct FakeAudioRig: AudioConformanceRig {
    private let fake = FakeNightAudioEngine()
    private let check: FakeHearingCheck

    /// Creates a rig with a new engine and a check that rises from -80 dBFS by 4 dB per second.
    public init() {
        self.init(now: { .now })
    }

    /// Creates a rig whose check takes its time from `now`.
    init(now: @escaping @Sendable () -> ContinuousClock.Instant) {
        check = FakeHearingCheck(risingBy: 4, engine: fake, now: now)
    }

    /// The fake engine.
    public var engine: any NightAudioEngine { fake }
    /// The fake hearing check.
    public var hearingCheck: any HearingCheck { check }
    /// The fake engine's sounding cue.
    public func soundingCue() async -> SoundingSound? { fake.sounding }
    /// The level of the fake engine's pink noise.
    public func noiseLevel() async -> DBFS? { fake.noiseLevel }
    /// The fake check's sound.
    public func soundingHearingCheck() async -> SoundingSound? { check.sounding }
    /// Sends `.routeChanged`.
    public func changeOutputDevice() async { fake.send(.routeChanged) }
    /// Does nothing: the fakes only ever hear about real changes.
    public func notifyRouteWithoutChange() async {}
    /// Sends `.interruptionBegan`.
    public func beginInterruption() async { fake.send(.interruptionBegan) }
    /// Sends `.interruptionEnded`.
    public func endInterruption() async { fake.send(.interruptionEnded) }
    /// Sends one sample, at -160 or 0 dBFS. Without a night, or during an interruption, sends nothing.
    public func feedMicrophone(_ input: MicrophoneInput) async {
        guard fake.isCapturing else { return }
        fake.send(
            MicLevelSample(
                time: Date(timeIntervalSince1970: 1_700_000_000),
                rms: level(input == .silence ? -160 : 0), cuePlaying: fake.sounding != nil))
    }
    /// Ends a cue that has sounded for 5 s.
    public func passAudioTime(_ seconds: Double) async { fake.passAudioTime(seconds) }
    /// Makes the fake engine refuse to start a night.
    public func denyMicrophone() async { fake.denyMicrophone() }
}

/// The rig for ``FakeStudySoundPlayer``.
public struct FakeStudySoundRig: StudySoundRig {
    private let fake = FakeStudySoundPlayer()

    /// Creates a rig with a new player.
    public init() {}

    /// The fake player.
    public var player: any StudySoundPlayer { fake }
    /// The signature the fake is playing, if any.
    public func playingSignatures() async -> [SignatureID] { fake.playing.map { [$0] } ?? [] }
    /// Stops the fake's loop without a call.
    public func unplugHeadphones() async { fake.stopByItself() }
    /// Silences the fake's loop, which then stays silent, as the contract allows.
    public func switchHeadphones() async { fake.switchHeadphones() }
}

// MARK: Night engine

/// Checks that a ``NightAudioEngine`` follows docs/CONTRACTS.md.
public enum NightAudioEngineConformance {
    /// Returns every rule the engine breaks; empty if it conforms.
    ///
    /// - Parameter make: Returns a new rig each time it is called.
    public static func run(
        _ make: @escaping @Sendable () async throws -> any AudioConformanceRig
    ) async -> [Violation] {
        let report = Report()
        for (rule, check) in groups {
            await report.group(rule, make) { rig in
                let bench = try await Bench(rule, rig, report)
                try await cleaningUp {
                    try await check(bench)
                } with: {
                    await bench.cancelCheck(rule)
                    _ = try? await bench.end("engine.endNight")
                }
            }
        }
        return report.violations
    }

    /// Each group runs on a new rig. The name is reported if the rig can't be made.
    private static let groups: [(String, @Sendable (Bench) async throws -> Void)] = [
        ("engine.play", cuesSoundAtTheirLevel),
        ("engine.signature", cuesUseTheirOwnSound),
        ("engine.speaker", aNightWorksOnASpeaker),
        ("engine.clamp", cuesAreClamped),
        ("engine.soundingCueDrops", aSoundingCueDrops),
        ("engine.lowerCeiling", theCeilingOnlyGoesDown),
        ("engine.floor", levelsStopAtTheFloor),
        ("engine.invalidReduction", badReductionsAreRefused),
        ("engine.invalidLevel", badCuesAreRefused),
        ("engine.invalidLevel", badStartsAreRefused),
        ("engine.notRunning", nothingWorksWithoutANight),
        ("engine.alreadyRunning", aNightCannotRestart),
        ("engine.alreadyRunning", aRefusedRestartKeepsCuesBlocked),
        ("engine.errorOrder", stateIsCheckedBeforeValues),
        ("engine.stopCues", stopCuesStopsThem),
        ("engine.endNight", aNewNightStartsAfresh),
        ("engine.stopBeforeReport", cuesStopBeforeARouteChangeIsReported),
        ("engine.stopBeforeReport", cuesStopBeforeAnInterruptionIsReported),
        ("engine.routeBlocks", aRouteChangeBlocksCuesForTheNight),
        ("engine.routeBlocks", aRouteChangeDuringACallIsNoticed),
        ("engine.noise", noisePlaysUntilTheNightEnds),
        ("engine.noise", aRouteChangeStopsTheNoiseForTheNight),
        ("engine.noise", aRouteChangeDuringACallStopsTheNoiseToo),
        ("engine.noise", anInterruptionStopsTheNoiseForTheNight),
        ("engine.noise", aNightBegunDuringACallHasNoNoise),
        ("engine.noiseLevel", noiseIsLimited),
        ("engine.cueEnds", aCueEndsByItself),
        ("engine.microphone", noNightStartsWithoutTheMicrophone),
        ("engine.micAfterInterruption", theMicrophoneComesBackAfterAnInterruption),
        ("engine.micAfterInterruption", theMicrophoneComesBackAfterAChangeDuringACall),
        ("engine.interruptionBlocks", anInterruptionBlocksCuesUntilItEnds),
        ("engine.interruptionBlocks", anEarlierInterruptionBlocksCuesToo),
        ("engine.hearingCheckNeeded", aStaleCheckIsRefused),
        ("engine.hearingCheckNeeded", aChangeDuringANightCountsForTheNext),
        ("engine.hearingCheckNeeded", aChangeThatIsUndoneCounts),
        ("engine.hearingCheckNeeded", aChangeUndoneDuringANightCountsForTheNext),
        ("engine.hearingCheckNeeded", aChangeDuringACallWithoutANightCounts),
        ("engine.hearingCheckNeeded", aChangeUndoneDuringACallCounts),
        ("engine.hearingCheckNeeded", anInterruptionNeedsNoNewCheck),
        ("engine.ignoresRouteNotifications", aNotificationWithoutAChangeDoesNothing),
        ("engine.streamsFinish", streamsFinishAtEndNight),
        ("engine.streamsFinish", streamsFinishWithoutANight),
        ("engine.streamsStayOpen", streamsSurviveRefusedStarts),
        ("engine.streamsStayOpen", streamsSurviveAStartWithoutTheMicrophone),
        ("engine.streamsEveryNight", streamsWorkOnASecondNight),
        ("engine.independentStreams", eachEventStreamGetsEverything),
        ("engine.independentStreams", eachMicStreamGetsEverything),
        ("engine.independentStreams", aLateMicStreamGetsNothingEarlier),
        ("engine.micLevelRange", micLevelsStayInRange),
        ("engine.cuePlaying", samplesSayWhenACueSounds),
        ("engine.cuePlaying", samplesSayWhenACueHasEnded),
    ]

    // MARK: Cues and the ceiling

    private static func cuesSoundAtTheirLevel(_ bench: Bench) async throws {
        let rule = "engine.play"
        try await bench.begin(rule, ceiling: -40)
        for (signature, value) in [(sigA, -45.0), (sigB, -60), (sigA, -40)] {
            try await bench.play(rule, signature, value)
            try await bench.expectSounding(rule, "a cue played at \(value)", value)
        }
    }

    private static func cuesUseTheirOwnSound(_ bench: Bench) async throws {
        let rule = "engine.signature"
        try await bench.begin(rule, ceiling: -40)
        for signature in [sigA, sigB, sigA] {
            try await bench.play(rule, signature, -45)
            bench.report.expectEqual(
                rule, "the sound of a cue for \(signature.rawValue)",
                try await bench.sounding(rule)?.signature.rawValue ?? "none", signature.rawValue)
        }
    }

    private static func aNightWorksOnASpeaker(_ bench: Bench) async throws {
        let rule = "engine.speaker"
        try await bench.begin(rule, source: .speaker(distanceMeters: 1.5), ceiling: -40)
        try await bench.play(rule, sigA, -45)
        try await bench.expectSounding(rule, "a cue at -45 on a speaker", -45)
        try await bench.play(rule, sigA, -10)
        try await bench.expectSounding(rule, "a cue at -10 on a speaker, ceiling -40", -40)
    }

    private static func cuesAreClamped(_ bench: Bench) async throws {
        let rule = "engine.clamp"
        try await bench.begin(rule, ceiling: -40)
        for value in [-39, -10, 0.0] {
            try await bench.play(rule, sigA, value)
            try await bench.expectSounding(rule, "a cue at \(value) under a ceiling of -40", -40)
        }
        try await bench.lower(rule, by: 6)
        try await bench.play(rule, sigA, -40)
        try await bench.expectSounding(rule, "a cue at -40 after lowering the ceiling to -46", -46)
    }

    private static func aSoundingCueDrops(_ bench: Bench) async throws {
        let rule = "engine.soundingCueDrops"
        try await bench.begin(rule, ceiling: -40)
        try await bench.play(rule, sigA, -40)
        try await bench.lower(rule, by: 6)
        try await bench.expectSounding(
            rule, "a cue sounding at -40 when the ceiling drops to -46", -46)
        try await bench.play(rule, sigA, -60)
        try await bench.lower(rule, by: 6)
        try await bench.expectSounding(
            rule, "a cue sounding at -60 when the ceiling drops to -52", -60)
    }

    private static func theCeilingOnlyGoesDown(_ bench: Bench) async throws {
        let rule = "engine.lowerCeiling"
        try await bench.begin(rule, ceiling: -40)
        for (decibels, expected) in [(0, -40), (6, -46), (0.5, -46.5), (0, -46.5)] {
            let ceiling = try await bench.lower(rule, by: decibels)
            report(bench, rule, "the ceiling after lowering by \(decibels)", ceiling, expected)
        }
    }

    private static func levelsStopAtTheFloor(_ bench: Bench) async throws {
        let rule = "engine.floor"
        try await bench.begin(rule, ceiling: -40)
        report(
            bench, rule, "the ceiling after lowering -40 by 500",
            try await bench.lower(rule, by: 500), -160)
        try await bench.end(rule)
        try await bench.begin(rule, noise: -200, ceiling: -200)
        report(
            bench, rule, "a ceiling of -200, lowered by 0", try await bench.lower(rule, by: 0), -160
        )
        try await bench.end(rule)
        try await bench.begin(rule, ceiling: -40)
        try await bench.play(rule, sigA, -200)
        if let sounding = try await bench.sounding(rule) {
            report(bench, rule, "a cue played at -200", sounding.level, -160)
        }
    }

    private static func badReductionsAreRefused(_ bench: Bench) async throws {
        let rule = "engine.invalidReduction"
        let engine = bench.engine
        try await bench.begin(rule, ceiling: -40)
        for bad in [-3, Double.nan, .infinity, -.infinity] {
            try await bench.report.refuse(
                rule, "lowerCeiling(byDecibels: \(bad))", NightAudioError.invalidCeilingReduction
            ) { try await engine.lowerCeiling(byDecibels: bad) }
            report(
                bench, rule, "the ceiling after trying to lower it by \(bad)",
                try await bench.lower(rule, by: 0), -40)
        }
        try await bench.play(rule, sigA, -10)
        try await bench.expectSounding(rule, "a cue at -10 after refused reductions", -40)
    }

    // MARK: Errors

    private static func badCuesAreRefused(_ bench: Bench) async throws {
        let rule = "engine.invalidLevel"
        try await bench.begin(rule, ceiling: -40)
        for bad in badLevels {
            try await bench.refusePlay(rule, "play at \(bad)", bad, .invalidLevel)
            try await bench.expectSilence(rule, "after refusing a cue at \(bad)")
        }
    }

    private static func badStartsAreRefused(_ bench: Bench) async throws {
        let rule = "engine.invalidLevel"
        for bad in badLevels {
            for (noise, ceiling) in [(-50, bad), (bad, -40)] {
                let what = "beginNight with noise \(noise) and ceiling \(ceiling)"
                try await bench.refuseBegin(rule, what, noise, ceiling, .invalidLevel)
                try await bench.refusePlay(rule, "play after a refused \(what)", -50, .notRunning)
                try await bench.end(rule)
            }
        }
    }

    private static func nothingWorksWithoutANight(_ bench: Bench) async throws {
        let rule = "engine.notRunning"
        let engine = bench.engine
        for moment in ["before the first night", "after a night has ended"] {
            try await bench.refusePlay(rule, "play \(moment)", -50, .notRunning)
            try await bench.report.refuse(
                rule, "lowerCeiling \(moment)", NightAudioError.notRunning
            ) { try await engine.lowerCeiling(byDecibels: 3) }
            try await bench.expectSilence(rule, moment)
            try await bench.begin(rule, ceiling: -40)
            try await bench.end(rule)
        }
    }

    private static func aNightCannotRestart(_ bench: Bench) async throws {
        let rule = "engine.alreadyRunning"
        try await bench.begin(rule, ceiling: -40)
        try await bench.lower(rule, by: 6)
        try await bench.playAndHear(rule)
        try await bench.refuseBegin(
            rule, "beginNight during a night, with other levels", -35, -20, .alreadyRunning)
        bench.report.expectLevel(
            rule, "the pink noise after a refused restart", try await bench.noise(rule), -50)
        try await bench.expectSounding(rule, "a cue sounding at -60 during a refused restart", -60)
        report(
            bench, rule, "the ceiling after a refused restart", try await bench.lower(rule, by: 0),
            -46)
        try await bench.play(rule, sigA, -10)
        try await bench.expectSounding(rule, "a cue at -10 after a refused restart", -46)
    }

    private static func aRefusedRestartKeepsCuesBlocked(_ bench: Bench) async throws {
        let rule = "engine.alreadyRunning"
        let what = "play after a refused restart"
        try await bench.begin(rule, ceiling: -40)
        try await bench.beginInterruption(rule)
        try await bench.refuseBegin(
            rule, "beginNight during an interrupted night", -50, -40, .alreadyRunning)
        try await bench.refusePlay(rule, "\(what), interrupted", -50, .cuesBlocked)
        try await bench.endInterruption(rule)
        try await bench.changeOutputDevice(rule)
        try await bench.refuseBegin(
            rule, "beginNight during a night, after a route change", -50, -40, .alreadyRunning)
        try await bench.refusePlay(rule, "\(what), after a route change", -50, .cuesBlocked)
    }

    private static func stateIsCheckedBeforeValues(_ bench: Bench) async throws {
        let rule = "engine.errorOrder"
        let engine = bench.engine
        try await bench.refusePlay(rule, "play at NaN with no night", .nan, .notRunning)
        try await bench.report.refuse(
            rule, "lowerCeiling(byDecibels: -1) with no night", NightAudioError.notRunning
        ) { try await engine.lowerCeiling(byDecibels: -1) }
        try await bench.begin(rule, ceiling: -40)
        try await bench.refuseBegin(
            rule, "beginNight at NaN during a night", .nan, .nan, .alreadyRunning)
        try await bench.beginInterruption(rule)
        try await bench.refusePlay(
            rule, "play at NaN during an interruption", .nan, .cuesBlocked)
        try await bench.endInterruption(rule)
        try await bench.changeOutputDevice(rule)
        try await bench.refusePlay(rule, "play at NaN after a route change", .nan, .cuesBlocked)
        try await bench.refuseBegin(
            rule, "beginNight during a night, after a route change", -50, -40, .alreadyRunning)
        try await bench.end(rule)
        try await bench.refuseBegin(
            rule, "beginNight at NaN after a route change", .nan, .nan, .hearingCheckNeeded)
        try await bench.refusePlay(
            rule, "play with no night, after a route change", -50, .notRunning)
    }

    // MARK: Stopping

    private static func stopCuesStopsThem(_ bench: Bench) async throws {
        let rule = "engine.stopCues"
        let engine = bench.engine
        try await bench.begin(rule, ceiling: -40)
        try await bench.playAndHear(rule)
        try await bench.report.run(rule, "stopCues") { await engine.stopCues() }
        try await bench.expectSilence(rule, "after stopCues")
        try await bench.beginInterruption(rule)
        try await bench.endInterruption(rule)
        try await bench.expectSilence(rule, "after stopCues and a whole interruption")
        try await bench.play(rule, sigB, -45)
        try await bench.expectSounding(rule, "a cue after stopCues", -45)
    }

    private static func aNewNightStartsAfresh(_ bench: Bench) async throws {
        let rule = "engine.endNight"
        try await bench.begin(rule, ceiling: -60)
        try await bench.playAndHear(rule)
        try await bench.end(rule)
        try await bench.expectSilence(rule, "after endNight")
        try await bench.completeCheck(rule)
        try await bench.begin(rule, ceiling: -40)
        try await bench.play(rule, sigA, -10)
        try await bench.expectSounding(rule, "a cue at -10 on the next night, ceiling -40", -40)
    }

    private static func cuesStopBeforeARouteChangeIsReported(_ bench: Bench) async throws {
        try await expectStop(bench, before: .routeChanged) { await $0.changeOutputDevice() }
    }

    private static func cuesStopBeforeAnInterruptionIsReported(_ bench: Bench) async throws {
        try await expectStop(bench, before: .interruptionBegan) { await $0.beginInterruption() }
    }

    /// Measures the sounding cue at the moment a reader receives the event.
    private static func expectStop(
        _ bench: Bench, before event: AudioEvent,
        _ cause: @escaping @Sendable (any AudioConformanceRig) async -> Void
    ) async throws {
        let rule = "engine.stopBeforeReport"
        let rig = bench.rig
        try await bench.begin(rule, ceiling: -40)
        let events = try await bench.events(rule)
        try await bench.playAndHear(rule)
        let heard = try await bench.report.run(rule, "waiting for \(event)") {
            async let atEvent = levelWhenReported(event, events, rig)
            // Let the reader start waiting, so that it looks as soon as the event arrives.
            try? await Task.sleep(for: .milliseconds(10))
            await cause(rig)
            return await atEvent
        }
        switch heard {
        case .none:
            bench.report.fail(rule, "expected the stream to report \(event), but it finished")
        case .some(let sounding):
            bench.report.expect(
                rule, "the cue when \(event) arrives", sounding == nil, "no sound",
                got: describe(sounding))
        }
    }

    private static func levelWhenReported(
        _ event: AudioEvent, _ events: AsyncStream<AudioEvent>, _ rig: any AudioConformanceRig
    ) async -> SoundingSound?? {
        for await next in events where next == event {
            return .some(await rig.soundingCue())
        }
        return .none
    }

    // MARK: Blocking

    private static func noisePlaysUntilTheNightEnds(_ bench: Bench) async throws {
        let rule = "engine.noise"
        for night in ["first", "second"] {
            try await bench.begin(rule, ceiling: -40)
            try await bench.expectNoise(rule, "during the \(night) night", true)
            try await bench.end(rule)
            try await bench.expectNoise(rule, "after the \(night) night", false)
        }
    }

    private static func aRouteChangeStopsTheNoiseForTheNight(_ bench: Bench) async throws {
        let rule = "engine.noise"
        try await bench.begin(rule, ceiling: -40)
        try await bench.expectNoise(rule, "before the output changes", true)
        try await bench.changeOutputDevice(rule)
        try await bench.expectNoise(rule, "after the output changed", false)
        // None of these may bring it back. First, a change as when the earbuds connect again.
        try await bench.changeOutputDevice(rule)
        try await bench.expectNoise(rule, "after the output changed twice", false)
        try await bench.beginInterruption(rule)
        try await bench.endInterruption(rule)
        try await bench.expectNoise(rule, "after the output changed and an interruption", false)
        try await bench.completeCheck(rule)
        try await bench.refuseBegin(
            rule, "beginNight during a night, after the output changed", -50, -40, .alreadyRunning)
        try await bench.expectNoise(rule, "after the output changed and a refused restart", false)
        // The night goes on without it.
        let mic = try await bench.mic(rule)
        try await bench.feed(rule, .silence)
        try await bench.end(rule)
        let samples = try await bench.collect(rule, "micLevels() to finish", mic)
        bench.report.expect(
            rule, "samples after the output changed", !samples.isEmpty, "at least one", got: "none")
        try await bench.begin(rule, ceiling: -40)
        try await bench.expectNoise(rule, "on the night after the output changed", true)
    }

    private static func aRouteChangeDuringACallStopsTheNoiseToo(_ bench: Bench) async throws {
        let rule = "engine.noise"
        try await bench.begin(rule, ceiling: -40)
        try await bench.beginInterruption(rule)
        try await bench.changeOutputDevice(rule)
        try await bench.expectNoise(
            rule, "after the output changed during an interruption", false)
        try await bench.endInterruption(rule)
        try await bench.expectNoise(
            rule, "once the interruption in which the output changed has ended", false)
        // As when the earbuds connect again.
        try await bench.changeOutputDevice(rule)
        try await bench.expectNoise(rule, "after a second change of output", false)
    }

    private static func anInterruptionStopsTheNoiseForTheNight(_ bench: Bench) async throws {
        let rule = "engine.noise"
        try await bench.begin(rule, ceiling: -40)
        try await bench.expectNoise(rule, "before an interruption", true)
        try await bench.beginInterruption(rule)
        try await bench.expectNoise(rule, "during an interruption", false)
        try await bench.endInterruption(rule)
        try await bench.expectNoise(rule, "after an interruption", false)
        try await bench.play(rule, sigA, -45)
        try await bench.expectNoise(rule, "after an interruption and a new cue", false)
        try await bench.end(rule)
        try await bench.begin(rule, ceiling: -40)
        try await bench.expectNoise(rule, "on the night after an interruption", true)
    }

    private static func aNightBegunDuringACallHasNoNoise(_ bench: Bench) async throws {
        let rule = "engine.noise"
        try await bench.beginInterruption(rule)
        // Refusing to start is fine too.
        _ = try await bench.tryToBegin(rule, "beginNight during an interruption")
        try await bench.expectNoise(rule, "after beginNight during an interruption", false)
        try await bench.endInterruption(rule)
        try await bench.end(rule)
        try await bench.begin(rule, ceiling: -40)
        try await bench.expectNoise(rule, "on the night after that", true)
    }

    private static func noiseIsLimited(_ bench: Bench) async throws {
        let rule = "engine.noiseLevel"
        let levels = [(-50.0, true), (-30, true), (-10, false), (0, false)]
        let speaker = SoundSource.speaker(distanceMeters: 1.5)
        for (source, asked, isAllowed) in levels.map({ (SoundSource.earbuds, $0.0, $0.1) })
            + levels.map({ (speaker, $0.0, $0.1) })
        {
            try await bench.begin(rule, source: source, noise: asked, ceiling: -40)
            let got = try await bench.noise(rule)
            let what = "the pink noise when asked for \(asked) on \(source)"
            if isAllowed {
                bench.report.expectLevel(rule, what, got, asked)
            } else {
                // -160 is silence, and NaN is never in the range.
                bench.report.expect(
                    rule, what,
                    got.map { !isSilence($0) && $0.value <= -30 + Report.tolerance } ?? false,
                    "noise at -30 dBFS or below", got: got.map { "\($0.value) dBFS" } ?? "no noise")
            }
            try await bench.end(rule)
        }
    }

    private static func aCueEndsByItself(_ bench: Bench) async throws {
        let rule = "engine.cueEnds"
        try await bench.begin(rule, ceiling: -40)
        for signature in [sigA, sigB] {
            let cue = "a cue of \(signature.rawValue)"
            try await bench.playAndHear(rule, signature)
            try await bench.passAudioTime(rule, 5.1)
            try await bench.expectSilence(rule, "5.1 s after \(cue)")
            bench.report.expectLevel(
                rule, "the pink noise 5.1 s after \(cue)", try await bench.noise(rule), -50)
            try await bench.passAudioTime(rule, 3)
            try await bench.expectSilence(rule, "8.1 s after \(cue)")
            bench.report.expectLevel(
                rule, "the pink noise 8.1 s after \(cue)", try await bench.noise(rule), -50)
        }
    }

    private static func aRouteChangeBlocksCuesForTheNight(_ bench: Bench) async throws {
        let rule = "engine.routeBlocks"
        try await bench.begin(rule, ceiling: -40)
        try await bench.playAndHear(rule)
        try await bench.changeOutputDevice(rule)
        try await bench.expectSilence(rule, "after a route change")
        try await bench.refusePlay(rule, "play after a route change", -50, .cuesBlocked)
        try await bench.beginInterruption(rule)
        try await bench.endInterruption(rule)
        try await bench.refusePlay(
            rule, "play after a route change and a whole interruption", -50, .cuesBlocked)
        try await bench.expectSilence(rule, "after an interruption ended and refused cues")
        report(
            bench, rule, "the ceiling lowered by 3 while cues are blocked",
            try await bench.lower(rule, by: 3), -43)
        try await bench.end(rule)
        try await bench.completeCheck(rule)
        try await bench.begin(rule, ceiling: -40)
        try await bench.play(rule, sigA, -45)
        try await bench.expectSounding(rule, "a cue on the night after a route change", -45)
    }

    /// An engine that misses the change would play cues on the new output, perhaps the speaker, at a level
    /// that was set for the old one.
    private static func aRouteChangeDuringACallIsNoticed(_ bench: Bench) async throws {
        let rule = "engine.routeBlocks"
        let what = "after the output changed during an interruption"
        let events = try await bench.events(rule)
        try await bench.begin(rule, ceiling: -40)
        try await bench.playAndHear(rule)
        try await bench.beginInterruption(rule)
        try await bench.changeOutputDevice(rule)
        try await bench.endInterruption(rule)
        try await bench.expectSilence(rule, "\(what) and it ended")
        try await bench.refusePlay(rule, "play \(what) and it ended", -50, .cuesBlocked)
        try await bench.expectSilence(rule, "\(what) and a refused cue")
        try await bench.end(rule)
        let reported = try await bench.collect(rule, "events() to finish", events)
        bench.report.expect(
            rule, "the events \(what)", reported.count { $0 == .routeChanged } == 1,
            "routeChanged once", got: reported)
        try await bench.refuseBegin(
            rule, "the next beginNight \(what)", -50, -40, .hearingCheckNeeded)
    }

    private static func anInterruptionBlocksCuesUntilItEnds(_ bench: Bench) async throws {
        let rule = "engine.interruptionBlocks"
        try await bench.begin(rule, ceiling: -40)
        try await bench.playAndHear(rule)
        try await bench.beginInterruption(rule)
        try await bench.expectSilence(rule, "during an interruption")
        try await bench.refusePlay(rule, "play during an interruption", -50, .cuesBlocked)
        try await bench.expectSilence(rule, "after a refused cue")
        report(
            bench, rule, "the ceiling lowered by 3 during an interruption",
            try await bench.lower(rule, by: 3), -43)
        try await bench.endInterruption(rule)
        try await bench.expectSilence(rule, "once the interruption ends, before a new cue")
        try await bench.play(rule, sigA, -45)
        try await bench.expectSounding(rule, "a cue after the interruption", -45)
    }

    private static func anEarlierInterruptionBlocksCuesToo(_ bench: Bench) async throws {
        let rule = "engine.interruptionBlocks"
        try await bench.beginInterruption(rule)
        // The system may not let a real engine start now. That is safe, as long as no night is then in
        // progress.
        if try await bench.tryToBegin(rule, "beginNight during an interruption") {
            try await bench.refusePlay(
                rule, "play in a night begun during an interruption", -50, .cuesBlocked)
            try await bench.expectSilence(rule, "in a night begun during an interruption")
        } else {
            try await bench.refusePlay(
                rule, "play after beginNight failed during an interruption", -50, .notRunning)
        }
        try await bench.endInterruption(rule)
        try await bench.end(rule)
        try await bench.begin(rule, ceiling: -40)
        try await bench.play(rule, sigA, -45)
        try await bench.expectSounding(rule, "a cue after the interruption", -45)
    }

    // MARK: Hearing check

    private static func aStaleCheckIsRefused(_ bench: Bench) async throws {
        let rule = "engine.hearingCheckNeeded"
        let check = bench.check
        try await bench.completeCheck(rule)
        try await bench.changeOutputDevice(rule)
        for attempt in ["first", "second"] {
            try await bench.refuseBegin(
                rule, "\(attempt) beginNight after the output changed", -50, -40,
                .hearingCheckNeeded)
        }
        try await bench.refusePlay(rule, "play after a refused start", -50, .notRunning)
        try await bench.beginCheck(rule)
        try await bench.refuseBegin(
            rule, "beginNight after only starting a check", -50, -40, .hearingCheckNeeded)
        try await bench.report.run(rule, "cancel") { await check.cancel() }
        try await bench.refuseBegin(
            rule, "beginNight after cancelling a check", -50, -40, .hearingCheckNeeded)
        try await bench.completeCheck(rule)
        try await bench.begin(rule, ceiling: -40)
    }

    private static func aChangeDuringANightCountsForTheNext(_ bench: Bench) async throws {
        let rule = "engine.hearingCheckNeeded"
        try await bench.completeCheck(rule)
        try await bench.begin(rule, ceiling: -40)
        try await bench.changeOutputDevice(rule)
        try await bench.end(rule)
        try await bench.refuseBegin(
            rule, "beginNight after the output changed during the last night", -50, -40,
            .hearingCheckNeeded)
        try await bench.completeCheck(rule)
        try await bench.begin(rule, ceiling: -40)
    }

    /// The output is the same as at the check again, so an engine that only compares the two would start.
    private static func aChangeThatIsUndoneCounts(_ bench: Bench) async throws {
        let rule = "engine.hearingCheckNeeded"
        try await bench.completeCheck(rule)
        for _ in 1...2 { try await bench.changeOutputDevice(rule) }
        try await bench.refuseBegin(
            rule, "beginNight after the output changed and changed back", -50, -40,
            .hearingCheckNeeded)
        try await bench.completeCheck(rule)
        try await bench.begin(rule, ceiling: -40)
    }

    private static func aChangeUndoneDuringANightCountsForTheNext(_ bench: Bench) async throws {
        let rule = "engine.hearingCheckNeeded"
        try await bench.completeCheck(rule)
        try await bench.begin(rule, ceiling: -40)
        for _ in 1...2 { try await bench.changeOutputDevice(rule) }
        try await bench.end(rule)
        try await bench.refuseBegin(
            rule, "beginNight after the output changed and changed back during the last night", -50,
            -40, .hearingCheckNeeded)
        try await bench.completeCheck(rule)
        try await bench.begin(rule, ceiling: -40)
    }

    private static func aChangeDuringACallWithoutANightCounts(_ bench: Bench) async throws {
        let rule = "engine.hearingCheckNeeded"
        try await bench.completeCheck(rule)
        try await bench.beginInterruption(rule)
        try await bench.changeOutputDevice(rule)
        try await bench.endInterruption(rule)
        try await bench.refuseBegin(
            rule, "beginNight after the output changed during an interruption", -50, -40,
            .hearingCheckNeeded)
        try await bench.completeCheck(rule)
        try await bench.begin(rule, ceiling: -40)
        // The change is dealt with, so it may not block this night's cues.
        try await bench.play(rule, sigA, -45)
        try await bench.expectSounding(rule, "a cue after that change and a new check", -45)
    }

    /// An engine that only looks at the output once the interruption has ended would miss both changes.
    private static func aChangeUndoneDuringACallCounts(_ bench: Bench) async throws {
        let rule = "engine.hearingCheckNeeded"
        try await bench.completeCheck(rule)
        try await bench.beginInterruption(rule)
        for _ in 1...2 { try await bench.changeOutputDevice(rule) }
        try await bench.endInterruption(rule)
        try await bench.refuseBegin(
            rule, "beginNight after the output changed and changed back during an interruption",
            -50, -40, .hearingCheckNeeded)
        try await bench.completeCheck(rule)
        try await bench.begin(rule, ceiling: -40)
    }

    private static func anInterruptionNeedsNoNewCheck(_ bench: Bench) async throws {
        let rule = "engine.hearingCheckNeeded"
        try await bench.completeCheck(rule)
        try await bench.beginInterruption(rule)
        try await bench.endInterruption(rule)
        try await bench.begin(rule, ceiling: -40)
    }

    // MARK: Streams

    private static func streamsFinishAtEndNight(_ bench: Bench) async throws {
        let rule = "engine.streamsFinish"
        let (early, earlyMic) = (try await bench.events(rule), try await bench.mic(rule))
        try await bench.begin(rule, ceiling: -40)
        let (late, lateMic) = (try await bench.events(rule), try await bench.mic(rule))
        try await bench.end(rule)
        for stream in [early, late] {
            _ = try await bench.collect(rule, "events() to finish at endNight", stream)
        }
        for stream in [earlyMic, lateMic] {
            _ = try await bench.collect(rule, "micLevels() to finish at endNight", stream)
        }
    }

    private static func streamsFinishWithoutANight(_ bench: Bench) async throws {
        let rule = "engine.streamsFinish"
        let (events, mic) = (try await bench.events(rule), try await bench.mic(rule))
        try await bench.end(rule)
        _ = try await bench.collect(rule, "events() to finish at endNight with no night", events)
        _ = try await bench.collect(rule, "micLevels() to finish at endNight with no night", mic)
    }

    private static func streamsSurviveRefusedStarts(_ bench: Bench) async throws {
        let rule = "engine.streamsStayOpen"
        let (events, mic) = (try await bench.events(rule), try await bench.mic(rule))
        try await bench.refuseBegin(rule, "beginNight at NaN", .nan, .nan, .invalidLevel)
        try await bench.changeOutputDevice(rule)
        try await bench.refuseBegin(
            rule, "beginNight after the output changed", -50, -40, .hearingCheckNeeded)
        try await bench.completeCheck(rule)
        try await bench.begin(rule, ceiling: -40)
        try await bench.refuseBegin(rule, "beginNight during a night", -50, -40, .alreadyRunning)
        try await bench.feed(rule, .silence)
        try await bench.beginInterruption(rule)
        try await bench.end(rule)
        bench.report.expectEqual(
            rule, "events on a stream opened before three refused starts",
            try await bench.collect(rule, "events() to finish", events),
            [.routeChanged, .interruptionBegan])
        let samples = try await bench.collect(rule, "micLevels() to finish", mic)
        bench.report.expect(
            rule, "samples after refused starts", !samples.isEmpty, "at least one", got: "none")
    }

    private static func streamsSurviveAStartWithoutTheMicrophone(_ bench: Bench) async throws {
        let rule = "engine.streamsStayOpen"
        let events = try await bench.events(rule)
        try await bench.denyMicrophone(rule)
        _ = try await bench.tryToBegin(rule, "beginNight without the microphone")
        try await bench.beginInterruption(rule)
        try await bench.end(rule)
        // No check of micLevels(): without the microphone, it has nothing to show that it is open.
        bench.report.expectEqual(
            rule, "events on a stream opened before a start without the microphone",
            try await bench.collect(rule, "events() to finish", events), [.interruptionBegan])
    }

    private static func streamsWorkOnASecondNight(_ bench: Bench) async throws {
        let rule = "engine.streamsEveryNight"
        for night in ["first", "second"] {
            let (events, mic) = (try await bench.events(rule), try await bench.mic(rule))
            try await bench.completeCheck(rule)
            try await bench.begin(rule, ceiling: -40)
            try await bench.feed(rule, .silence)
            try await bench.beginInterruption(rule)
            try await bench.endInterruption(rule)
            try await bench.end(rule)
            bench.report.expectEqual(
                rule, "events on the \(night) night",
                try await bench.collect(rule, "events() to finish", events),
                [.interruptionBegan, .interruptionEnded])
            let samples = try await bench.collect(rule, "micLevels() to finish", mic)
            bench.report.expect(
                rule, "samples on the \(night) night", !samples.isEmpty, "at least one",
                got: "none")
        }
    }

    private static func aNotificationWithoutAChangeDoesNothing(_ bench: Bench) async throws {
        let rule = "engine.ignoresRouteNotifications"
        let events = try await bench.events(rule)
        try await bench.completeCheck(rule)
        try await bench.notifyRoute(rule)
        try await bench.begin(rule, ceiling: -40)
        try await bench.playAndHear(rule)
        try await bench.notifyRoute(rule)
        try await bench.expectSounding(rule, "a cue at -60 after a mere notification", -60)
        try await bench.play(rule, sigB, -45)
        try await bench.expectSounding(rule, "a new cue at -45 after a mere notification", -45)
        try await bench.end(rule)
        bench.report.expectEqual(
            rule, "events after mere notifications",
            try await bench.collect(rule, "events() to finish", events), [])
        try await bench.begin(rule, ceiling: -40)
    }

    private static func eachEventStreamGetsEverything(_ bench: Bench) async throws {
        let rule = "engine.independentStreams"
        let (first, second) = (try await bench.events(rule), try await bench.events(rule))
        try await bench.begin(rule, ceiling: -40)
        try await bench.beginInterruption(rule)
        let late = try await bench.events(rule)
        try await bench.endInterruption(rule)
        try await bench.changeOutputDevice(rule)
        try await bench.end(rule)
        // Read one after another: if they are secretly one stream, the later ones come up short.
        let everything: [AudioEvent] = [.interruptionBegan, .interruptionEnded, .routeChanged]
        let streams: [(String, AsyncStream<AudioEvent>, [AudioEvent])] = [
            ("the first stream", first, everything), ("the second stream", second, everything),
            ("a stream opened during the interruption", late, Array(everything.dropFirst())),
        ]
        for (what, stream, expected) in streams {
            bench.report.expectEqual(
                rule, "events in \(what)",
                try await bench.collect(rule, "\(what) to finish", stream),
                expected)
        }
    }

    private static func eachMicStreamGetsEverything(_ bench: Bench) async throws {
        let rule = "engine.independentStreams"
        let streams = [try await bench.mic(rule), try await bench.mic(rule)]
        try await bench.begin(rule, ceiling: -40)
        try await bench.feed(rule, .silence)
        try await bench.end(rule)
        for (index, stream) in streams.enumerated() {
            let samples = try await bench.collect(rule, "micLevels() to finish", stream)
            bench.report.expect(
                rule, "samples in micLevels() stream \(index + 1) of 2", !samples.isEmpty,
                "at least one", got: "none")
        }
    }

    private static func aLateMicStreamGetsNothingEarlier(_ bench: Bench) async throws {
        let rule = "engine.independentStreams"
        try await bench.begin(rule, ceiling: -40)
        try await bench.feed(rule, .fullScale)
        let late = try await bench.mic(rule)
        try await bench.feed(rule, .silence)
        try await bench.end(rule)
        let levels = try await bench.collect(rule, "micLevels() to finish", late).map(\.rms.value)
        bench.report.expect(
            rule, "samples in a micLevels() stream opened after a full-scale sound",
            !levels.isEmpty && !levels.contains { abs($0) <= Report.tolerance },
            "some, but none at 0", got: levels)
    }

    // MARK: Microphone

    private static func noNightStartsWithoutTheMicrophone(_ bench: Bench) async throws {
        let rule = "engine.microphone"
        try await bench.denyMicrophone(rule)
        let what = "beginNight without the microphone"
        if try await bench.tryToBegin(rule, what) {
            bench.report.fail(rule, "\(what): expected it to throw, but it returned")
        }
        try await bench.expectNoise(rule, "after \(what)", false)
        try await bench.refusePlay(rule, "play after \(what)", -50, .notRunning)
    }

    private static func theMicrophoneComesBackAfterAnInterruption(_ bench: Bench) async throws {
        try await expectMicrophoneBack(bench, "after an interruption") { _, _ in }
    }

    private static func theMicrophoneComesBackAfterAChangeDuringACall(
        _ bench: Bench
    ) async throws {
        let when = "after an interruption in which the output changed"
        try await expectMicrophoneBack(bench, when) { try await $0.changeOutputDevice($1) }
    }

    /// Checks that samples arrive again after an interruption in which `event` happens.
    private static func expectMicrophoneBack(
        _ bench: Bench, _ when: String, during event: (Bench, String) async throws -> Void
    ) async throws {
        let rule = "engine.micAfterInterruption"
        let mic = try await bench.mic(rule)
        try await bench.begin(rule, ceiling: -40)
        try await bench.feed(rule, .silence)
        try await bench.beginInterruption(rule)
        try await event(bench, rule)
        try await bench.endInterruption(rule)
        // Louder than anything before, so that an earlier sample can't be taken for it.
        try await bench.feed(rule, .fullScale)
        try await bench.end(rule)
        let levels = try await bench.collect(rule, "micLevels() to finish", mic).map(\.rms.value)
        bench.report.expect(
            rule, "samples of a full-scale sound \(when)",
            levels.contains { abs($0) <= Report.tolerance }, "at least one at 0", got: levels)
    }

    private static func micLevelsStayInRange(_ bench: Bench) async throws {
        let rule = "engine.micLevelRange"
        let mic = try await bench.mic(rule)
        try await bench.begin(rule, ceiling: -40)
        for input in MicrophoneInput.allCases { try await bench.feed(rule, input) }
        try await bench.end(rule)
        let levels = try await bench.collect(rule, "micLevels() to finish", mic).map(\.rms.value)
        for value in levels where !isValid(value) {
            bench.report.fail(rule, "a sample: expected a level in -160...0, but got \(value)")
        }
        for (what, expected) in [("digital silence", -160.0), ("a full-scale sound", 0)] {
            bench.report.expect(
                rule, "samples of \(what)",
                levels.contains { abs($0 - expected) <= Report.tolerance },
                "at least one at \(expected)", got: levels)
        }
    }

    private static func samplesSayWhenACueSounds(_ bench: Bench) async throws {
        let rule = "engine.cuePlaying"
        let engine = bench.engine
        for cueSounds in [false, true] {
            let mic = try await bench.mic(rule)
            try await bench.begin(rule, ceiling: -40)
            if cueSounds { try await bench.playAndHear(rule) }
            try await bench.feed(rule, .silence)
            try await bench.report.run(rule, "endNight") { await engine.endNight() }
            let flags = try await bench.collect(rule, "micLevels() to finish", mic).map(
                \.cuePlaying)
            // With a cue, windows before or after it may still say false.
            bench.report.expect(
                rule, "cuePlaying in samples \(cueSounds ? "during" : "without") a cue",
                !flags.isEmpty && flags.contains(true) == cueSounds,
                cueSounds ? "at least one true" : "only false", got: flags)
        }
    }

    /// A flag that stays true would hide the sleeper's movements, so cues would go on.
    private static func samplesSayWhenACueHasEnded(_ bench: Bench) async throws {
        let rule = "engine.cuePlaying"
        try await bench.begin(rule, ceiling: -40)
        try await bench.playAndHear(rule)
        try await bench.passAudioTime(rule, 5.1)
        let mic = try await bench.mic(rule)
        try await bench.feed(rule, .silence)
        try await bench.end(rule)
        let flags = try await bench.collect(rule, "micLevels() to finish", mic).map(\.cuePlaying)
        bench.report.expect(
            rule, "cuePlaying in samples after a cue has ended by itself",
            !flags.isEmpty && !flags.contains(true), "only false", got: flags)
    }

    private static func report(
        _ bench: Bench, _ rule: String, _ what: String, _ got: DBFS, _ expected: Double
    ) {
        bench.report.expectLevel(rule, what, got, expected)
    }
}

private func isValid(_ value: Double) -> Bool {
    value.isFinite && value >= -160 && value <= 0
}

/// Whether a level is -160 dBFS, the level of a gain of 0.
private func isSilence(_ level: DBFS) -> Bool { level.value <= -160 + Report.tolerance }

private func describe(_ sound: SoundingSound?) -> String {
    sound.map { "\($0.signature.rawValue) at \($0.level.value) dBFS" } ?? "no sound"
}

/// Runs `body`, then `cleanUp`, also if `body` throws, so that no sound is left playing.
private func cleaningUp(
    _ body: () async throws -> Void, with cleanUp: () async -> Void
) async throws {
    do {
        try await body()
    } catch {
        await cleanUp()
        throw error
    }
    await cleanUp()
}

/// A hearing check starts here or below, in dBFS. Below this its level may change freely.
private let checkFloor = -80.0

/// A hearing check never goes above this level, in dBFS, and ends by itself soon after reaching it.
private let checkTop = -20.0

/// The most that a hearing check may rise in a time, in decibels: 5 per second, in steps of up to 0.5.
///
/// Measure the time from before the first call to after the last, so that a slow machine can't make a
/// correct check fail.
private func highestRise(in time: Duration) -> Double { 5 * (time / .seconds(1)) + 0.5 }

/// A rig with the steps that the engine checks share. Every step reports `rule` if it goes wrong.
private struct Bench: Sendable {
    let rig: any AudioConformanceRig
    let report: Report
    let engine: any NightAudioEngine
    let check: any HearingCheck
    let time: SuiteTime

    init(
        _ rule: String, _ rig: any AudioConformanceRig, _ report: Report, _ time: SuiteTime = .real
    ) async throws {
        self.rig = rig
        self.report = report
        self.time = time
        engine = try await report.run(rule, "getting the engine") { rig.engine }
        check = try await report.run(rule, "getting the hearing check") { rig.hearingCheck }
    }

    func begin(
        _ rule: String, source: SoundSource = .earbuds, noise: Double = -50, ceiling: Double
    ) async throws {
        let engine = engine
        try await report.run(rule, "beginNight with ceiling \(ceiling)") {
            try await engine.beginNight(
                source: source, noiseLevel: level(noise), ceiling: level(ceiling))
        }
    }

    /// Tries to begin a night where an engine may refuse, with any error. Returns whether it began.
    func tryToBegin(_ rule: String, _ what: String) async throws -> Bool {
        let engine = engine
        return try await report.run(rule, what) {
            do {
                try await engine.beginNight(
                    source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
                return true
            } catch { return false }
        }
    }

    func refuseBegin(
        _ rule: String, _ what: String, _ noise: Double, _ ceiling: Double,
        _ expected: NightAudioError
    ) async throws {
        let engine = engine
        try await report.refuse(rule, what, expected) {
            try await engine.beginNight(
                source: .earbuds, noiseLevel: level(noise), ceiling: level(ceiling))
        }
    }

    func end(_ rule: String) async throws {
        let engine = engine
        try await report.run(rule, "endNight") { await engine.endNight() }
    }

    func play(_ rule: String, _ signature: SignatureID, _ value: Double) async throws {
        let engine = engine
        try await report.run(rule, "play at \(value)") {
            try await engine.play(signature: signature, level: level(value))
        }
    }

    func refusePlay(
        _ rule: String, _ what: String, _ value: Double, _ expected: NightAudioError
    ) async throws {
        let engine = engine
        try await report.refuse(rule, what, expected) {
            try await engine.play(signature: sigA, level: level(value))
        }
    }

    /// Plays a cue and stops the group if it can't be heard, because a check that it later goes
    /// silent would mean nothing.
    func playAndHear(_ rule: String, _ signature: SignatureID = sigA) async throws {
        try await play(rule, signature, -60)
        guard try await sounding(rule) != nil else {
            report.fail(rule, "a cue at -60: expected to hear it, but got no sound")
            throw GroupStopped()
        }
    }

    @discardableResult
    func lower(_ rule: String, by decibels: Double) async throws -> DBFS {
        let engine = engine
        return try await report.run(rule, "lowerCeiling(byDecibels: \(decibels))") {
            try await engine.lowerCeiling(byDecibels: decibels)
        }
    }

    // The rig's actions run the engine's own handlers, so they need the time limit too.

    func changeOutputDevice(_ rule: String) async throws {
        let rig = rig
        try await report.run(rule, "changing the output device") { await rig.changeOutputDevice() }
    }

    func beginInterruption(_ rule: String) async throws {
        let rig = rig
        try await report.run(rule, "beginning an interruption") { await rig.beginInterruption() }
    }

    func endInterruption(_ rule: String) async throws {
        let rig = rig
        try await report.run(rule, "ending an interruption") { await rig.endInterruption() }
    }

    func notifyRoute(_ rule: String) async throws {
        let rig = rig
        try await report.run(rule, "a route notification without a change") {
            await rig.notifyRouteWithoutChange()
        }
    }

    func feed(_ rule: String, _ input: MicrophoneInput) async throws {
        let rig = rig
        try await report.run(rule, "feeding the microphone \(input)") {
            await rig.feedMicrophone(input)
        }
    }

    func passAudioTime(_ rule: String, _ seconds: Double) async throws {
        let rig = rig
        try await report.run(rule, "passing \(seconds) s of audio time") {
            await rig.passAudioTime(seconds)
        }
    }

    func denyMicrophone(_ rule: String) async throws {
        let rig = rig
        try await report.run(rule, "denying the microphone") { await rig.denyMicrophone() }
    }

    func noise(_ rule: String) async throws -> DBFS? {
        let rig = rig
        return try await report.run(rule, "noiseLevel") { await rig.noiseLevel() }
    }

    func sounding(_ rule: String) async throws -> SoundingSound? {
        let rig = rig
        return try await report.run(rule, "soundingCue") { await rig.soundingCue() }
    }

    func soundingCheck(_ rule: String) async throws -> SoundingSound? {
        let rig = rig
        return try await report.run(rule, "soundingHearingCheck") {
            await rig.soundingHearingCheck()
        }
    }

    /// Begins a check and stops the group if it makes no sound, because a check that it later goes
    /// silent would mean nothing.
    @discardableResult
    func beginAudibleCheck(
        _ rule: String, _ signature: SignatureID = sigA, source: SoundSource = .earbuds
    ) async throws -> SoundingSound {
        try await beginCheck(rule, signature, source: source)
        guard let sound = try await soundingCheck(rule) else {
            report.fail(rule, "the check's sound after begin(): expected one, but got no sound")
            throw GroupStopped()
        }
        return sound
    }

    /// Begins a check and follows its sound until a second after it reaches -80, or with `untilItEnds`
    /// until it ends by itself. It must start at -80 or below, reach -80 within a second of `begin`
    /// returning, and keep rising from there, but never faster than allowed since `begin` or any earlier
    /// reading. Below -80 the level may change freely.
    ///
    /// With `untilItEnds`, it must also stay at -20 or below, reach -20, and be silent within 10 s of
    /// that. Those are reported as `hearing.top` and `hearing.endsByItself`. The contract sets no slowest
    /// rise, but a check that needs more than two minutes is reported, because its end can't be checked.
    func watchRise(
        _ rule: String, _ what: String, _ signature: SignatureID, _ source: SoundSource,
        untilItEnds: Bool = false
    ) async throws {
        let ending = "hearing.endsByItself"
        // A time before each reading, and the level read, counted as at least -80. The start counts as
        // a reading of -80.
        var earlier = [(at: time.now(), level: checkFloor)]
        // The first reading at or above -80, and a time after it.
        var first: (at: ContinuousClock.Instant, level: Double)?
        // The highest level read: times before and after the reading that set it.
        var highest = (before: time.now(), after: time.now(), level: checkFloor)
        // A time after the first reading at -20.
        var reachedTop: ContinuousClock.Instant?
        try await beginCheck(rule, signature, source: source)
        let returned = time.now()
        while true {
            let now = time.now()
            guard let level = try await soundingCheck(rule)?.level.value else {
                // It may end the moment it reaches -20, so the last reading can be just below that.
                let possible = highest.level + highestRise(in: time.now() - highest.before)
                if untilItEnds, first != nil, possible >= checkTop - Report.tolerance {
                    return try await refuseHeard(ending, "heard() after \(what) ended by itself")
                }
                report.fail(rule, "\(what): expected its sound, but got no sound")
                throw GroupStopped()
            }
            let end = time.now()
            // A gain that passed through a `Float` can put -160 a hair lower.
            guard isValid(level) || abs(level - -160) <= Report.tolerance else {
                report.fail(rule, "\(what): expected a level in -160...0, but got \(level)")
                return
            }
            let limit = earlier.map { $0.level + highestRise(in: end - $0.at) }.min() ?? checkFloor
            guard level <= limit else {
                report.fail(rule, "\(what): expected at most \(limit) dBFS, but got \(level)")
                return
            }
            guard level <= checkTop + Report.tolerance else {
                report.fail("hearing.top", "\(what): expected at most -20 dBFS, but got \(level)")
                return
            }
            earlier.append((now, max(level, checkFloor)))
            if level > highest.level + Report.tolerance { highest = (now, end, level) }
            if level >= checkTop - Report.tolerance { reachedTop = reachedTop ?? end }
            if let first {
                let hasRisen = level > first.level + Report.tolerance
                if !untilItEnds, hasRisen, now - first.at >= .seconds(1) { return }
                if !hasRisen, now - first.at >= .seconds(3) {
                    report.fail(
                        rule,
                        "\(what): expected it to rise within 3 s and stay up, but it went from "
                            + "\(first.level) to \(level) dBFS")
                    return
                }
                if let reachedTop {
                    // A stop may fade out for 50 ms.
                    if now - reachedTop > .milliseconds(10_050) {
                        report.fail(
                            ending,
                            "\(what): expected no sound 10 s after it reached -20 dBFS, but got "
                                + "\(level)")
                        return
                    }
                } else if now - highest.after >= .seconds(3) {
                    report.fail(
                        rule,
                        "\(what): expected it to keep rising to -20 dBFS, but it stayed at or below "
                            + "\(highest.level) for 3 s")
                    return
                } else if now - returned > .seconds(120) {
                    report.fail(
                        ending, "\(what): expected -20 dBFS within two minutes, but got \(level)")
                    return
                }
            } else if level >= checkFloor - Report.tolerance {
                first = (end, level)
            } else if now - returned > .seconds(1) {
                report.fail(
                    rule, "\(what): expected it to reach -80 dBFS within 1 s, but got \(level)")
                return
            }
            await time.wait(.milliseconds(100))
        }
    }

    func cancelCheck(_ rule: String) async {
        let check = check
        _ = try? await report.run(rule, "cancel()") { await check.cancel() }
    }

    func expectCheckSilent(_ rule: String, _ when: String) async throws {
        let sound = try await soundingCheck(rule)
        report.expect(
            rule, "the check's sound \(when)", sound == nil, "no sound", got: describe(sound))
    }

    func expectSounding(_ rule: String, _ what: String, _ expected: Double) async throws {
        report.expectLevel(rule, what, try await sounding(rule)?.level, expected)
    }

    func expectSilence(_ rule: String, _ when: String) async throws {
        let sound = try await sounding(rule)
        report.expect(
            rule, "the sounding cue \(when)", sound == nil, "no sound", got: describe(sound))
    }

    func expectNoise(_ rule: String, _ when: String, _ expected: Bool) async throws {
        let isPlaying = try await noise(rule).map { !isSilence($0) } ?? false
        report.expect(
            rule, "the pink noise \(when)", isPlaying == expected,
            expected ? "it to play" : "silence", got: isPlaying ? "noise" : "silence")
    }

    func events(_ rule: String) async throws -> AsyncStream<AudioEvent> {
        let engine = engine
        return try await report.run(rule, "events()") { engine.events() }
    }

    func mic(_ rule: String) async throws -> AsyncStream<MicLevelSample> {
        let engine = engine
        return try await report.run(rule, "micLevels()") { engine.micLevels() }
    }

    /// Reads a stream until it finishes.
    func collect<Element: Sendable>(
        _ rule: String, _ what: String, _ stream: AsyncStream<Element>
    ) async throws -> [Element] {
        try await report.run(rule, "waiting for \(what)") {
            var elements: [Element] = []
            for await element in stream { elements.append(element) }
            return elements
        }
    }

    func beginCheck(
        _ rule: String, _ signature: SignatureID = sigA, source: SoundSource = .earbuds
    ) async throws {
        let check = check
        try await report.run(rule, "HearingCheck.begin") {
            try await check.begin(signature: signature, source: source)
        }
    }

    @discardableResult
    func completeCheck(_ rule: String, source: SoundSource = .earbuds) async throws -> DBFS {
        try await beginCheck(rule, source: source)
        return try await hear(rule)
    }

    func hear(_ rule: String) async throws -> DBFS {
        let check = check
        return try await report.run(rule, "heard()") { try await check.heard() }
    }

    func refuseHeard(_ rule: String, _ what: String) async throws {
        let check = check
        try await report.refuse(rule, what, HearingCheckError.notRunning) {
            try await check.heard()
        }
    }
}

// MARK: Hearing check

/// Checks that a ``HearingCheck`` follows docs/CONTRACTS.md.
public enum HearingCheckConformance {
    /// Returns every rule the check breaks; empty if it conforms.
    ///
    /// - Parameter make: Returns a new rig each time it is called.
    public static func run(
        _ make: @escaping @Sendable () async throws -> any AudioConformanceRig
    ) async -> [Violation] {
        await run(time: .real, make)
    }

    /// Runs the suite in a time that the rigs must share.
    static func run(
        time: SuiteTime, _ make: @escaping @Sendable () async throws -> any AudioConformanceRig
    ) async -> [Violation] {
        let report = Report()
        func group(_ rule: String, _ body: @Sendable (String, Bench) async throws -> Void) async {
            await report.group(rule, make) { rig in
                let bench = try await Bench(rule, rig, report, time)
                try await cleaningUp {
                    try await body(rule, bench)
                } with: {
                    await bench.cancelCheck(rule)
                }
            }
        }

        await group("hearing.notRunning") { rule, bench in
            try await bench.refuseHeard(rule, "heard() before any check")
        }
        await group("hearing.levelRange") { rule, bench in
            for source in [SoundSource.earbuds, .speaker(distanceMeters: 1.5)] {
                let heard = try await bench.completeCheck(rule, source: source).value
                bench.report.expect(
                    rule, "heard() with \(source)", isValid(heard), "a level in -160...0",
                    got: heard)
            }
        }
        await group("hearing.fadesIn") { rule, bench in
            try await bench.watchRise(
                rule, "a check nobody answers", sigA, .earbuds, untilItEnds: true)
            try await bench.watchRise(rule, "a check on earbuds", sigA, .earbuds)
            let speaker = SoundSource.speaker(distanceMeters: 1.5)
            try await bench.watchRise(rule, "a check restarted on a speaker", sigB, speaker)
            _ = try await bench.hear(rule)
            try await bench.watchRise(rule, "a check after heard()", sigB, speaker)
        }
        await group("hearing.level") { rule, bench in
            for source in [SoundSource.earbuds, .speaker(distanceMeters: 1.5)] {
                try await bench.beginCheck(rule, source: source)
                // Rise a little, so that a check which returns its starting level is caught.
                await time.wait(.milliseconds(500))
                let reading = time.now()
                guard let before = try await bench.soundingCheck(rule)?.level.value else {
                    bench.report.fail(
                        rule, "half a second into a check: expected its sound, but got no sound")
                    return
                }
                let heard = try await bench.hear(rule).value
                let limit = max(before, checkFloor) + highestRise(in: time.now() - reading)
                bench.report.expect(
                    rule, "heard() with \(source), sounding at \(before) just before",
                    heard >= before - Report.tolerance && heard <= limit,
                    "\(before) to \(limit)", got: heard)
            }
        }
        await group("hearing.signature") { rule, bench in
            for signature in [sigB, sigA] {
                let sound = try await bench.beginAudibleCheck(rule, signature)
                bench.report.expectEqual(
                    rule, "the sound of a check for \(signature.rawValue)",
                    sound.signature.rawValue, signature.rawValue)
                _ = try await bench.hear(rule)
            }
        }
        await group("hearing.stops") { rule, bench in
            let check = bench.check
            try await bench.beginAudibleCheck(rule)
            _ = try await bench.hear(rule)
            try await bench.expectCheckSilent(rule, "after heard()")

            try await bench.beginAudibleCheck(rule)
            await bench.cancelCheck(rule)
            try await bench.expectCheckSilent(rule, "after cancel()")

            try await bench.beginAudibleCheck(rule)
            try await bench.beginInterruption(rule)
            try await bench.expectCheckSilent(rule, "during an interruption")
            try await bench.report.refuse(
                rule, "begin() during an interruption", HearingCheckError.interrupted
            ) { try await check.begin(signature: sigA, source: .earbuds) }
            try await bench.expectCheckSilent(rule, "after a refused begin()")
            try await bench.endInterruption(rule)
            try await bench.expectCheckSilent(rule, "after the interruption")

            try await bench.beginAudibleCheck(rule)
            try await bench.changeOutputDevice(rule)
            try await bench.expectCheckSilent(rule, "after the output changed")
        }
        await group("hearing.ignoresRouteNotifications") { rule, bench in
            try await bench.beginAudibleCheck(rule)
            try await bench.notifyRoute(rule)
            bench.report.expect(
                rule, "the check's sound after a mere notification",
                try await bench.soundingCheck(rule) != nil, "still sounding", got: "no sound")
            _ = try await bench.hear(rule)
        }
        await group("hearing.oncePerCheck") { rule, bench in
            try await bench.completeCheck(rule)
            try await bench.refuseHeard(rule, "heard() a second time")
        }
        await group("hearing.cancel") { rule, bench in
            // Cancelling with no check running must be harmless.
            await bench.cancelCheck(rule)
            try await bench.beginCheck(rule)
            await bench.cancelCheck(rule)
            try await bench.refuseHeard(rule, "heard() after cancel()")
            try await bench.completeCheck(rule)
        }
        await group("hearing.restart") { rule, bench in
            try await bench.beginCheck(rule)
            let sound = try await bench.beginAudibleCheck(rule, sigB)
            bench.report.expectEqual(
                rule, "the sound after begin() with sig-01, then sig-02",
                sound.signature.rawValue, sigB.rawValue)
            _ = try await bench.hear(rule)
            try await bench.refuseHeard(rule, "heard() a second time after begin() twice")
        }
        await group("hearing.routeCancels") { rule, bench in
            try await bench.beginCheck(rule)
            try await bench.changeOutputDevice(rule)
            try await bench.refuseHeard(rule, "heard() after the output changed")
            try await bench.completeCheck(rule)
        }
        await group("hearing.interruptionCancels") { rule, bench in
            try await bench.beginCheck(rule)
            try await bench.beginInterruption(rule)
            try await bench.refuseHeard(rule, "heard() during an interruption")
            try await bench.endInterruption(rule)
            try await bench.refuseHeard(rule, "heard() after an interruption")
        }
        await group("hearing.interrupted") { rule, bench in
            let check = bench.check
            try await bench.beginInterruption(rule)
            try await bench.report.refuse(
                rule, "begin() during an interruption", HearingCheckError.interrupted
            ) { try await check.begin(signature: sigA, source: .earbuds) }
            try await bench.endInterruption(rule)
            try await bench.refuseHeard(rule, "heard() after a refused begin()")
            try await bench.completeCheck(rule)
        }
        return report.violations
    }
}

// MARK: Study player

/// Checks that a ``StudySoundPlayer`` follows docs/CONTRACTS.md.
public enum StudySoundPlayerConformance {
    /// Returns every rule the player breaks; empty if it conforms.
    ///
    /// - Parameter make: Returns a new rig each time it is called. Up to four rigs are in use at the
    ///   same time, so they must not disturb each other.
    public static func run(
        _ make: @escaping @Sendable () async throws -> any StudySoundRig
    ) async -> [Violation] {
        await run { (rig: try await make(), time: .real) }
    }

    /// Runs the suite with a time for each rig, which that rig must share.
    static func run(
        _ make: @escaping @Sendable () async throws -> (rig: any StudySoundRig, time: SuiteTime)
    ) async -> [Violation] {
        let report = Report()

        @Sendable func start(
            _ rule: String, _ rig: any StudySoundRig, _ signature: SignatureID,
            _ mode: ListeningMode
        ) async throws {
            try await report.run(rule, "start") {
                try await rig.player.start(signature: signature, mode: mode)
            }
        }
        @Sendable func stop(_ rule: String, _ rig: any StudySoundRig) async throws {
            try await report.run(rule, "stop") { await rig.player.stop() }
        }
        @Sendable func expectPlaying(
            _ rule: String, _ when: String, _ rig: any StudySoundRig, _ expected: [SignatureID]
        ) async throws {
            let playing = try await report.run(rule, "playingSignatures") {
                await rig.playingSignatures()
            }
            report.expectEqual(
                rule, "the loops playing \(when)", playing.map(\.rawValue),
                expected.map(\.rawValue))
        }
        @Sendable func expectIsPlaying(
            _ rule: String, _ when: String, _ rig: any StudySoundRig, _ expected: Bool
        ) async throws {
            let isPlaying = try await report.run(rule, "isPlaying") { await rig.player.isPlaying }
            report.expectEqual(rule, "isPlaying \(when)", isPlaying, expected)
        }
        @Sendable func unplug(_ rule: String, _ rig: any StudySoundRig) async throws {
            try await report.run(rule, "unplugHeadphones") { await rig.unplugHeadphones() }
        }
        /// Watches the loops for 4.5 s and reports the first thing that is wrong. `allowed` lists what
        /// may play. A loop may come back once, and what is silent 2.5 s from now must stay silent.
        ///
        /// Each round counts as 0.1 s, however long it took. So the count never runs ahead of the
        /// clock, and after a time in which the whole process stood still a player gets its time.
        @Sendable func watch(
            _ rule: String, _ when: String, _ rig: any StudySoundRig, _ time: SuiteTime,
            allowed: [[SignatureID]]
        ) async throws {
            var wasSilent = false
            var hasComeBack = false
            var isOver = false
            var disagreed = false
            for tenths in 0...45 {
                if tenths > 0 { await time.wait(.milliseconds(100)) }
                let loops = try await report.run(rule, "playingSignatures") {
                    await rig.playingSignatures()
                }
                let isPlaying = try await report.run(rule, "isPlaying") {
                    await rig.player.isPlaying
                }
                let moment = "\(when), after \(Double(tenths) / 10) s"
                func fail(_ expected: String) {
                    report.fail(
                        rule,
                        "the loops playing \(moment): expected \(expected), "
                            + "but got \(loops.map(\.rawValue))")
                }

                // Every look counts here, also one that finds a loop for a moment only.
                guard allowed.contains(loops) else {
                    return fail(allowed.map { "\($0.map(\.rawValue))" }.joined(separator: " or "))
                }
                if !loops.isEmpty, wasSilent {
                    if isOver { return fail("lasting silence") }
                    if hasComeBack { return fail("a loop to come back only once") }
                    hasComeBack = true
                }
                wasSilent = loops.isEmpty
                if tenths >= 25, loops.isEmpty { isOver = true }

                // The loop may have come back between the two calls, so only a disagreement that is
                // still there at the next look counts.
                let disagrees = isPlaying == loops.isEmpty
                if disagrees, disagreed {
                    return report.fail(
                        rule,
                        "isPlaying \(moment): got \(isPlaying) while \(loops.map(\.rawValue)) played"
                    )
                }
                disagreed = disagrees
            }
        }
        @Sendable func group(
            _ rule: String,
            _ body: @escaping @Sendable (String, any StudySoundRig, SuiteTime) async throws -> Void
        ) async {
            await report.group(rule, make) { rig, time in
                try await cleaningUp {
                    try await body(rule, rig, time)
                } with: {
                    _ = try? await stop(rule, rig)
                }
            }
        }

        await group("player.start") { rule, rig, _ in
            // The last one starts the signature that is already looping.
            for (signature, mode) in [
                (sigA, ListeningMode.overMusic), (sigB, .alone), (sigB, .alone),
            ] {
                try await start(rule, rig, signature, mode)
                try await expectPlaying(
                    rule, "after start with \(signature.rawValue), \(mode)", rig, [signature])
            }
        }
        await group("player.stop") { rule, rig, _ in
            // Stopping when nothing plays must be harmless.
            try await stop(rule, rig)
            for round in ["first", "second"] {
                try await start(rule, rig, sigA, .alone)
                try await expectPlaying(rule, "after the \(round) start", rig, [sigA])
                try await stop(rule, rig)
                try await expectPlaying(rule, "after the \(round) stop", rig, [])
            }
        }
        await group("player.isPlaying") { rule, rig, _ in
            try await expectIsPlaying(rule, "on a new player", rig, false)
            try await expectPlaying(rule, "after asking a new player isPlaying", rig, [])
            for signature in [sigA, sigB] {
                let name = signature.rawValue
                try await start(rule, rig, signature, .alone)
                try await expectIsPlaying(rule, "after start with \(name)", rig, true)
                try await expectPlaying(
                    rule, "after start with \(name) and asking isPlaying", rig, [signature])
            }
            try await stop(rule, rig)
            try await expectIsPlaying(rule, "after stop", rig, false)
            try await start(rule, rig, sigA, .overMusic)
            try await expectIsPlaying(rule, "after a start that follows a stop", rig, true)
            try await unplug(rule, rig)
            try await expectIsPlaying(rule, "after the headphones went", rig, false)
        }
        await group("player.headphones") { rule, rig, _ in
            try await start(rule, rig, sigA, .alone)
            try await expectPlaying(rule, "after start", rig, [sigA])
            try await unplug(rule, rig)
            try await expectPlaying(rule, "after the headphones went", rig, [])
        }

        /// What happens right after a switch of headphones, and what may play then.
        typealias Next = @Sendable (String, any StudySoundRig) async throws -> Void
        let cases: [(when: String, next: Next, allowed: [[SignatureID]])] = [
            ("after a switch of headphones", { _, _ in }, [[], [sigA]]),
            ("after a switch of headphones and stop", { try await stop($0, $1) }, [[]]),
            ("after a switch and then no headphones", { try await unplug($0, $1) }, [[]]),
            (
                "after a switch of headphones and a new start",
                { try await start($0, $1, sigB, .alone) }, [[sigB]]
            ),
        ]
        // At the same time, because each one takes 4.5 s.
        await withTaskGroup { tasks in
            for (when, next, allowed) in cases {
                tasks.addTask {
                    await group("player.otherHeadphones") { rule, rig, time in
                        try await start(rule, rig, sigA, .alone)
                        try await expectPlaying(rule, "after start", rig, [sigA])
                        try await report.run(rule, "switchHeadphones") {
                            await rig.switchHeadphones()
                        }
                        try await next(rule, rig)
                        try await watch(rule, when, rig, time, allowed: allowed)
                    }
                }
            }
        }
        return report.violations
    }
}

#endif

import Foundation
import NightcueCore

private let sigA = SignatureID(rawValue: "sig-01")
private let sigB = SignatureID(rawValue: "sig-02")
private let badLevels = [0.5, Double.nan, .infinity, -.infinity]

private func level(_ value: Double) -> DBFS { DBFS(value: value) }

// MARK: Rigs

/// An audio engine and a hearing check on a test bench, for the conformance suites.
///
/// The bench stands in for the hardware: it can change the output, interrupt the audio, feed the
/// microphone, and measure what comes out. The engine and the check must be the real code under
/// test, sharing one audio session as they do in the app.
///
/// - The sounds `sig-01` and `sig-02` must exist, and keep sounding for at least a second.
/// - A new rig starts with no night, no check, no interruption, and no output change since the last
///   hearing check.
/// - Each action must return only after the engine and the check have handled it, and any event has
///   gone to every open stream. The suites look at the results straight away.
public protocol AudioConformanceRig: Sendable {
    /// The engine under test.
    var engine: any NightAudioEngine { get }
    /// The hearing check under test. It shares the engine's audio session.
    var hearingCheck: any HearingCheck { get }

    /// Returns the level of the cue sounding now, or nil if there is none.
    ///
    /// Measure what reaches the output, after every gain stage; don't return the level that was asked
    /// for. Leave out the pink noise. `play` has returned, so the cue counts as sounding even
    /// if its fade-in isn't over: report the level it is fading to. For a cue at -160 dBFS,
    /// which is silence, nil is fine too.
    func soundingCueLevel() async -> DBFS?

    /// Changes the output device, as when earbuds disconnect. Must be a real change as far as the
    /// engine can tell, not only a route notification.
    func changeOutputDevice() async

    /// Begins an interruption, as when a call comes in.
    func beginInterruption() async

    /// Ends the interruption, so that audio may play again.
    func endInterruption() async

    /// Feeds at least 100 ms of digital silence, all samples zero, through the engine's microphone
    /// input, so that it measures at least one whole window of it.
    func feedSilenceToMicrophone() async
}

/// A study sound player on a test bench, for ``StudySoundPlayerConformance``.
///
/// The sounds `sig-01` and `sig-02` must exist. A new rig plays nothing.
public protocol StudySoundRig: Sendable {
    /// The player under test.
    var player: any StudySoundPlayer { get }

    /// Returns the signature that is looping at the output now, or nil if there is none. Look at what
    /// is really playing; don't return the last one asked for.
    func playingSignature() async -> SignatureID?
}

/// The rig for ``FakeNightAudioEngine`` and a ``FakeHearingCheck`` linked to it.
public struct FakeAudioRig: AudioConformanceRig {
    private let fake = FakeNightAudioEngine()
    private let check: FakeHearingCheck

    /// Creates a rig with a new engine and a check that always hears -40 dBFS.
    public init() {
        check = FakeHearingCheck(levelWhenHeard: level(-40), engine: fake)
    }

    /// The fake engine.
    public var engine: any NightAudioEngine { fake }
    /// The fake hearing check.
    public var hearingCheck: any HearingCheck { check }
    /// The level of the fake's sounding cue.
    public func soundingCueLevel() async -> DBFS? { fake.soundingLevel }
    /// Sends `.routeChanged`.
    public func changeOutputDevice() async { fake.send(.routeChanged) }
    /// Sends `.interruptionBegan`.
    public func beginInterruption() async { fake.send(.interruptionBegan) }
    /// Sends `.interruptionEnded`.
    public func endInterruption() async { fake.send(.interruptionEnded) }
    /// Sends one sample at -160 dBFS.
    public func feedSilenceToMicrophone() async {
        fake.send(
            MicLevelSample(
                time: Date(timeIntervalSince1970: 1_800_000_000), rms: level(-160),
                cuePlaying: fake.soundingLevel != nil))
    }
}

/// The rig for ``FakeStudySoundPlayer``.
public struct FakeStudySoundRig: StudySoundRig {
    private let fake = FakeStudySoundPlayer()

    /// Creates a rig with a new player.
    public init() {}

    /// The fake player.
    public var player: any StudySoundPlayer { fake }
    /// The signature the fake is playing.
    public func playingSignature() async -> SignatureID? { fake.playing }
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
                let bench = Bench(rig: rig, report: report)
                do {
                    try await check(bench)
                } catch {
                    try await bench.end("engine.endNight")
                    throw error
                }
                try await bench.end("engine.endNight")
            }
        }
        return report.violations
    }

    /// Each group runs on a new rig. The name is reported if the rig can't be made.
    private static let groups: [(String, @Sendable (Bench) async throws -> Void)] = [
        ("engine.play", cuesSoundAtTheirLevel),
        ("engine.clamp", cuesAreClamped),
        ("engine.soundingCueDrops", aSoundingCueDrops),
        ("engine.lowerCeiling", theCeilingOnlyGoesDown),
        ("engine.floor", levelsStopAtTheFloor),
        ("engine.invalidReduction", badReductionsAreRefused),
        ("engine.invalidLevel", badCuesAreRefused),
        ("engine.invalidLevel", badStartsAreRefused),
        ("engine.notRunning", nothingWorksWithoutANight),
        ("engine.alreadyRunning", aNightCannotRestart),
        ("engine.errorOrder", stateIsCheckedBeforeValues),
        ("engine.stopCues", stopCuesStopsThem),
        ("engine.endNight", aNewNightStartsAfresh),
        ("engine.stopBeforeReport", cuesStopBeforeARouteChangeIsReported),
        ("engine.stopBeforeReport", cuesStopBeforeAnInterruptionIsReported),
        ("engine.routeBlocks", aRouteChangeBlocksCuesForTheNight),
        ("engine.interruptionBlocks", anInterruptionBlocksCuesUntilItEnds),
        ("engine.interruptionBlocks", anEarlierInterruptionBlocksCuesToo),
        ("engine.hearingCheckNeeded", aStaleCheckIsRefused),
        ("engine.hearingCheckNeeded", aChangeDuringANightCountsForTheNext),
        ("engine.hearingCheckNeeded", anInterruptionNeedsNoNewCheck),
        ("engine.streamsFinish", streamsFinishAtEndNight),
        ("engine.streamsFinish", streamsFinishWithoutANight),
        ("engine.streamsStayOpen", streamsSurviveAFailedStart),
        ("engine.independentStreams", eachEventStreamGetsEverything),
        ("engine.independentStreams", eachMicStreamGetsEverything),
        ("engine.micLevelRange", silenceIsFinite),
        ("engine.cuePlaying", samplesSayWhenACueSounds),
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
            report(bench, rule, "a cue played at -200", sounding, -160)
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
        try await bench.refuseBegin(rule, "beginNight during a night", -50, -20, .alreadyRunning)
        report(
            bench, rule, "the ceiling after a refused restart", try await bench.lower(rule, by: 0),
            -46)
        try await bench.play(rule, sigA, -10)
        try await bench.expectSounding(rule, "a cue at -10 after a refused restart", -46)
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
                got: sounding.map { "\($0.value) dBFS" } ?? "no sound")
        }
    }

    private static func levelWhenReported(
        _ event: AudioEvent, _ events: AsyncStream<AudioEvent>, _ rig: any AudioConformanceRig
    ) async -> DBFS?? {
        for await next in events where next == event {
            return .some(await rig.soundingCueLevel())
        }
        return .none
    }

    // MARK: Blocking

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
        try await bench.expectSilence(rule, "after refused cues")
        report(
            bench, rule, "the ceiling lowered by 3 while cues are blocked",
            try await bench.lower(rule, by: 3), -43)
        try await bench.end(rule)
        try await bench.completeCheck(rule)
        try await bench.begin(rule, ceiling: -40)
        try await bench.play(rule, sigA, -45)
        try await bench.expectSounding(rule, "a cue on the night after a route change", -45)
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
        try await bench.play(rule, sigA, -45)
        try await bench.expectSounding(rule, "a cue after the interruption", -45)
    }

    private static func anEarlierInterruptionBlocksCuesToo(_ bench: Bench) async throws {
        let rule = "engine.interruptionBlocks"
        let engine = bench.engine
        try await bench.beginInterruption(rule)
        // The system may not let a real engine start now. That is safe, so only a night that does
        // start is checked.
        let started = try await bench.report.run(rule, "beginNight during an interruption") {
            do {
                try await engine.beginNight(
                    source: .earbuds, noiseLevel: level(-50), ceiling: level(-40))
                return true
            } catch { return false }
        }
        if started {
            try await bench.refusePlay(
                rule, "play in a night begun during an interruption", -50, .cuesBlocked)
            try await bench.expectSilence(rule, "in a night begun during an interruption")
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
        let check = bench.rig.hearingCheck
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

    private static func streamsSurviveAFailedStart(_ bench: Bench) async throws {
        let rule = "engine.streamsStayOpen"
        let (events, mic) = (try await bench.events(rule), try await bench.mic(rule))
        try await bench.refuseBegin(rule, "beginNight at NaN", .nan, .nan, .invalidLevel)
        try await bench.begin(rule, ceiling: -40)
        try await bench.feedSilenceToMicrophone(rule)
        try await bench.beginInterruption(rule)
        try await bench.end(rule)
        bench.report.expectEqual(
            rule, "events after a failed start",
            try await bench.collect(rule, "events() to finish", events), [.interruptionBegan])
        let samples = try await bench.collect(rule, "micLevels() to finish", mic)
        bench.report.expect(
            rule, "samples after a failed start", !samples.isEmpty, "at least one", got: "none")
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
        try await bench.feedSilenceToMicrophone(rule)
        try await bench.end(rule)
        for (index, stream) in streams.enumerated() {
            let samples = try await bench.collect(rule, "micLevels() to finish", stream)
            bench.report.expect(
                rule, "samples in micLevels() stream \(index + 1) of 2", !samples.isEmpty,
                "at least one", got: "none")
        }
    }

    // MARK: Microphone

    private static func silenceIsFinite(_ bench: Bench) async throws {
        let rule = "engine.micLevelRange"
        let mic = try await bench.mic(rule)
        try await bench.begin(rule, ceiling: -40)
        try await bench.feedSilenceToMicrophone(rule)
        try await bench.end(rule)
        let levels = try await bench.collect(rule, "micLevels() to finish", mic).map(\.rms.value)
        for value in levels where !isValid(value) {
            bench.report.fail(rule, "a sample: expected a level in -160...0, but got \(value)")
        }
        bench.report.expect(
            rule, "samples of digital silence",
            levels.contains { abs($0 - -160) <= Report.tolerance }, "at least one at -160",
            got: levels)
    }

    private static func samplesSayWhenACueSounds(_ bench: Bench) async throws {
        let rule = "engine.cuePlaying"
        let engine = bench.engine
        for cueSounds in [false, true] {
            let mic = try await bench.mic(rule)
            try await bench.begin(rule, ceiling: -40)
            if cueSounds { try await bench.playAndHear(rule) }
            try await bench.feedSilenceToMicrophone(rule)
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

    private static func report(
        _ bench: Bench, _ rule: String, _ what: String, _ got: DBFS, _ expected: Double
    ) {
        bench.report.expectLevel(rule, what, got, expected)
    }
}

private func isValid(_ value: Double) -> Bool {
    value.isFinite && value >= -160 && value <= 0
}

/// A rig with the steps that the engine checks share. Every step reports `rule` if it goes wrong.
private struct Bench: Sendable {
    let rig: any AudioConformanceRig
    let report: Report
    var engine: any NightAudioEngine { rig.engine }

    func begin(_ rule: String, noise: Double = -50, ceiling: Double) async throws {
        let engine = engine
        try await report.run(rule, "beginNight with ceiling \(ceiling)") {
            try await engine.beginNight(
                source: .earbuds, noiseLevel: level(noise), ceiling: level(ceiling))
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
    func playAndHear(_ rule: String) async throws {
        try await play(rule, sigA, -60)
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

    func feedSilenceToMicrophone(_ rule: String) async throws {
        let rig = rig
        try await report.run(rule, "feeding the microphone silence") {
            await rig.feedSilenceToMicrophone()
        }
    }

    func sounding(_ rule: String) async throws -> DBFS? {
        let rig = rig
        return try await report.run(rule, "soundingCueLevel") { await rig.soundingCueLevel() }
    }

    func expectSounding(_ rule: String, _ what: String, _ expected: Double) async throws {
        report.expectLevel(rule, what, try await sounding(rule), expected)
    }

    func expectSilence(_ rule: String, _ when: String) async throws {
        let level = try await sounding(rule)
        report.expect(
            rule, "the sounding cue \(when)", level == nil, "no sound",
            got: level.map { "\($0.value) dBFS" } ?? "no sound")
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
        let check = rig.hearingCheck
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
        let check = rig.hearingCheck
        return try await report.run(rule, "heard()") { try await check.heard() }
    }

    func refuseHeard(_ rule: String, _ what: String) async throws {
        let check = rig.hearingCheck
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
        let report = Report()
        func group(_ rule: String, _ body: @Sendable (String, Bench) async throws -> Void) async {
            await report.group(rule, make) { rig in
                let bench = Bench(rig: rig, report: report)
                do {
                    try await body(rule, bench)
                } catch {
                    await cancel(rule, bench)
                    throw error
                }
                await cancel(rule, bench)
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
        await group("hearing.oncePerCheck") { rule, bench in
            try await bench.completeCheck(rule)
            try await bench.refuseHeard(rule, "heard() a second time")
        }
        await group("hearing.cancel") { rule, bench in
            // Cancelling with no check running must be harmless.
            await cancel(rule, bench)
            try await bench.beginCheck(rule)
            await cancel(rule, bench)
            try await bench.refuseHeard(rule, "heard() after cancel()")
            try await bench.completeCheck(rule)
        }
        await group("hearing.restart") { rule, bench in
            try await bench.beginCheck(rule)
            try await bench.beginCheck(rule, sigB)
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
            let check = bench.rig.hearingCheck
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

    private static func cancel(_ rule: String, _ bench: Bench) async {
        let check = bench.rig.hearingCheck
        _ = try? await bench.report.run(rule, "cancel()") { await check.cancel() }
    }
}

// MARK: Study player

/// Checks that a ``StudySoundPlayer`` follows docs/CONTRACTS.md.
public enum StudySoundPlayerConformance {
    /// Returns every rule the player breaks; empty if it conforms.
    ///
    /// - Parameter make: Returns a new rig each time it is called.
    public static func run(
        _ make: @escaping @Sendable () async throws -> any StudySoundRig
    ) async -> [Violation] {
        let report = Report()

        @Sendable func expectPlaying(
            _ rule: String, _ when: String, _ rig: any StudySoundRig, _ expected: SignatureID?
        ) async throws {
            let playing = try await report.run(rule, "playingSignature") {
                await rig.playingSignature()
            }
            report.expectEqual(
                rule, "the sound playing \(when)", playing?.rawValue ?? "none",
                expected?.rawValue ?? "none")
        }
        @Sendable func stop(_ rule: String, _ rig: any StudySoundRig) async throws {
            try await report.run(rule, "stop") { await rig.player.stop() }
        }

        await report.group("player.start", make) { rig in
            let rule = "player.start"
            for (signature, mode) in [(sigA, ListeningMode.overMusic), (sigB, .alone)] {
                try await report.run(rule, "start") {
                    try await rig.player.start(signature: signature, mode: mode)
                }
                try await expectPlaying(rule, "after start(mode: \(mode))", rig, signature)
            }
            try await stop(rule, rig)
        }
        await report.group("player.stop", make) { rig in
            let rule = "player.stop"
            // Stopping when nothing plays must be harmless.
            try await stop(rule, rig)
            for round in ["first", "second"] {
                try await report.run(rule, "start") {
                    try await rig.player.start(signature: sigA, mode: .alone)
                }
                try await expectPlaying(rule, "after the \(round) start", rig, sigA)
                try await stop(rule, rig)
                try await expectPlaying(rule, "after the \(round) stop", rig, nil)
            }
        }
        return report.violations
    }
}

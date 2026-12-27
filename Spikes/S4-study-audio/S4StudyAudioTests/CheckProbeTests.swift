import AVFoundation
import NightcueCore
import Synchronization
import Testing

@testable import NightcueAudio
@testable import S4StudyAudio

/// A check that does as the test says.
private final class PretendCheck: HearingCheck {
    struct State {
        var begins: [(sound: SignatureID, source: SoundSource)] = []
        var cancels = 0
        var failure: (any Error)?
        /// What a tap returns. Without a level it throws.
        var level: Double?
        var duringBegin: (@Sendable () async -> Void)?
    }
    let state = Mutex(State())

    func begin(signature: SignatureID, source: SoundSource) async throws {
        await state.withLock { $0.duringBegin }?()
        try state.withLock {
            $0.begins.append((signature, source))
            if let failure = $0.failure { throw failure }
        }
    }
    func heard() async throws -> DBFS {
        guard let level = state.withLock({ $0.level }) else { throw HearingCheckError.notRunning }
        return DBFS(value: level)
    }
    func cancel() async { state.withLock { $0.cancels += 1 } }
}

private final class PretendStudySound: StudySoundPlayer {
    let plays = Mutex(false)
    let starts = Mutex(0)
    func start(signature: SignatureID, mode: ListeningMode) async throws {
        plays.withLock { $0 = true }
        starts.withLock { $0 += 1 }
    }
    func stop() async { plays.withLock { $0 = false } }
    var isPlaying: Bool { get async { plays.withLock { $0 } } }
}

private final class PretendClock: Sendable {
    private let time = Mutex(1_000.0)
    var now: Double { time.withLock { $0 } }
    func pass(_ seconds: Double) { time.withLock { $0 += seconds } }
    func sleep(_ seconds: Double) async throws {
        let end = now + seconds
        while now < end - 0.0001 { try await Task.sleep(for: .milliseconds(2)) }
    }
}

@MainActor private final class Rows {
    var all: [String] = []
    var outputs = ["Headphones"]
}

@MainActor struct CheckProbeTests {
    private let module = PretendCheck()
    private let study = PretendStudySound()
    private let clock = PretendClock()
    private let rows = Rows()
    private let probe: Probe
    private let check: CheckProbe
    private let sound = SignatureID(rawValue: "sig-03")

    init() {
        let probe = Probe(
            player: study, now: { [clock] in clock.now },
            sleep: { [clock] in try await clock.sleep($0) },
            record: { [rows] in rows.all.append("\(CheckProbe.number($0, digits: 2)) \($1)") })
        self.probe = probe
        check = CheckProbe(
            check: module, probe: probe,
            phone: .init(
                outputs: { [rows] in rows.outputs.joined(separator: "+") },
                outputTypes: { [rows] in rows.outputs }, inputs: { "none" },
                isOtherAudioPlaying: { false }, permission: { "granted" }),
            now: { [clock] in clock.now }, sleep: { [clock] in try await clock.sleep($0) })
    }

    private func wait(until isTrue: () -> Bool) async throws {
        for _ in 0..<1_000 where !isTrue() { try await Task.sleep(for: .milliseconds(5)) }
        #expect(isTrue())
    }

    /// All five have been made and recorded.
    private func passTheLooks() async throws {
        let count = rows.all.count
        clock.pass(5)
        try await wait { rows.all.count >= count + 5 }
    }

    @Test func aBeginIsPassedOnAndRecorded() async throws {
        await check.begin(sound, .one, call: .rings)
        let begins = module.state.withLock { $0.begins }
        #expect(begins.count == 1 && begins.first?.sound == sound)
        #expect(begins.first?.source == .speaker(distanceMeters: 1))
        #expect(
            Array(rows.all.prefix(3)) == [
                "0.00 microphone granted, first question answered in 0.00 ms",
                "0.00 check called: sig-03, speaker, 1 m, it rings, no other audio, Debug build, Headphones, input none",
                "0.00 begin returned after 0.00 s, it rings",
            ])
    }

    @Test func theOutputsAreReadFiveTimes() async throws {
        await check.begin(sound, .earbuds, call: .none)
        rows.all = []
        for step in [0, 0.1, 0.4, 1.5] {
            clock.pass(step)
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(rows.all.isEmpty, "all together, once the last one is done")
        clock.pass(3)
        try await wait { rows.all.count == 5 }
        #expect(
            rows.all == [
                "0.00 0.0 s after begin: Headphones, input none",
                "0.10 0.1 s after begin: Headphones, input none",
                "0.50 0.5 s after begin: Headphones, input none",
                "2.00 2.0 s after begin: Headphones, input none",
                "5.00 5.0 s after begin: Headphones, input none",
            ])
    }

    @Test func aBeginThatThrowsSaysWhy() async throws {
        module.state.withLock { $0.failure = HearingCheckRefusal.unsuitableOutput }
        await check.begin(sound, .earbuds, call: .on)
        #expect(
            rows.all.last == "0.00 begin threw after 0.00 s: unsuitableOutput, call on, Headphones")
        #expect(!check.isRunning && !probe.isInCheck)
    }

    /// Neither the level nor how long the sound rose, which would tell it.
    @Test func theLevelIsNeverRecorded() async throws {
        module.state.withLock { $0.level = -47.3 }
        await probe.look()
        await check.begin(sound, .earbuds, call: .none)
        try await passTheLooks()
        clock.pass(18.7)
        probe.add("NOTICE something")
        probe.noteLock()
        try await wait { rows.all.contains { $0.contains("iPhone locked") } }
        // The app looks four times a second, and has a row of its own every minute.
        await probe.look()
        clock.pass(50)
        await probe.look()
        probe.add("NOTICE another")
        await check.heard()
        clock.pass(1)
        probe.add("NOTICE afterwards")
        await probe.look()
        for _ in 0..<60 {
            clock.pass(0.25)
            await probe.look()
        }
        #expect(check.level == -47.3, "the screen shows it")
        #expect(rows.all.contains("6.00 later in the check: NOTICE something"))
        #expect(rows.all.contains("6.00 later in the check: NOTICE another"))
        #expect(rows.all.contains("0.00 heard in the slow part, the first check like this"))
        #expect(rows.all.contains("1.00 NOTICE afterwards"))
        #expect(rows.all.contains("6.00 later in the check: iPhone locked"))
        for text in ["still running", "after the lock"] {
            #expect(!rows.all.contains { $0.contains(text) })
        }
        #expect(
            rows.all.filter { $0.contains("no look for") }.allSatisfy { $0.contains("a while") })
        for row in rows.all {
            #expect(!row.contains("47") && !row.contains("73.7") && !row.contains("23.7"), "\(row)")
            let time = row.split(separator: " ").first.flatMap { Double($0) }
            #expect(try #require(time) <= Probe.longestCheckTime, "\(row)")
        }
    }

    /// Posted before the tap, but written after it.
    @Test func aNoticeFromBeforeTheTapShowsNoTime() async throws {
        module.state.withLock { $0.level = -47 }
        await check.begin(sound, .earbuds, call: .none)
        clock.pass(30)
        probe.note("NOTICE late")
        await check.heard()
        try await wait { rows.all.contains { $0.contains("late") } }
        #expect(rows.all.contains("0.00 NOTICE late"))
    }

    @Test func repeatedChecksAreCompared() async throws {
        let checks = [(-47, CheckSource.earbuds), (-48.5, .earbuds), (-46, .earbuds)]
        for (level, source) in checks {
            module.state.withLock { $0.level = level }
            await check.begin(sound, source, call: .none)
            try await passTheLooks()
            await check.heard()
        }
        // Another output is another kind of check.
        rows.outputs = ["Speaker"]
        module.state.withLock { $0.level = -70 }
        await check.begin(sound, .one, call: .none)
        try await passTheLooks()
        await check.heard()
        // Only the first says the part, and the speaker's never: with the differences it would tell more.
        #expect(
            rows.all.filter { $0.contains("heard") } == [
                "0.00 heard in the slow part, the first check like this",
                "0.00 heard, -1.5 dB from the first check like this",
                "0.00 heard, +1.0 dB from the first check like this",
                "0.00 heard, the first check like this",
            ])
    }

    /// Neither the part nor how many looks there were, which would tell how early it was.
    @Test func anEarlyTapTellsNothing() async throws {
        module.state.withLock { $0.level = -75 }
        await check.begin(sound, .earbuds, call: .none)
        for step in [0, 0.1, 0.4, 1.5] {
            clock.pass(step)
            try await Task.sleep(for: .milliseconds(50))
        }
        await check.heard()
        clock.pass(10)
        try await Task.sleep(for: .milliseconds(100))
        #expect(rows.all.last == "0.00 heard, the first check like this")
        #expect(!rows.all.contains { $0.contains("s after begin") })
    }

    /// Without a level, what iOS did isn't lost.
    @Test func aCancelKeepsTheLooksSoFar() async throws {
        await check.begin(sound, .earbuds, call: .none)
        try await Task.sleep(for: .milliseconds(100))
        await check.cancel()
        #expect(rows.all.contains("0.00 0.0 s after begin: Headphones, input none"))
    }

    /// A row that is due from before the check would come during it or after it.
    @Test func aLockFromBeforeTheCheckGetsNoSecondRow() async throws {
        probe.noteLock()
        try await wait { rows.all.contains { $0.contains("iPhone locked") } }
        await check.begin(sound, .earbuds, call: .none)
        clock.pass(11)
        await probe.look()
        await check.cancel()
        await probe.look()
        #expect(!rows.all.contains { $0.contains("after the lock") })
    }

    // MARK: At the wrong moment

    /// Otherwise it would rise, and S4 wouldn't know.
    @Test func aTapBeforeBeginReturnsCancelsIt() async throws {
        let isHeld = Mutex(true)
        let hasBegun = Mutex(false)
        module.state.withLock {
            $0.duringBegin = {
                hasBegun.withLock { $0 = true }
                while isHeld.withLock({ $0 }) { try? await Task.sleep(for: .milliseconds(2)) }
            }
        }
        let begin = Task { await check.begin(sound, .earbuds, call: .none) }
        try await wait { hasBegun.withLock { $0 } }
        await check.heard()
        #expect(module.state.withLock { $0.cancels } == 1)
        isHeld.withLock { $0 = false }
        await begin.value
        #expect(!check.isRunning && !probe.isInCheck)
        #expect(rows.all.contains("0.00 tapped before begin returned"))
    }

    /// The check has ended by itself, which S4 isn't told. The study sound after it has times and 10 minutes of its own.
    @Test(arguments: [false, true]) func aStudySoundAfterACheckIsItsOwn(isLater: Bool) async throws
    {
        probe.beforePlay = { [check] in await check.cancel() }
        await check.begin(sound, .earbuds, call: .none)
        clock.pass(400)
        await check.look()
        if isLater {
            probe.startLater(sound, .alone, from: "a test")
            clock.pass(15)
            try await wait { study.starts.withLock { $0 } == 1 }
        } else {
            try await probe.start(sound, .alone, from: "a test")
        }
        #expect(module.state.withLock { $0.cancels } == 1)
        #expect(!check.isRunning && !probe.isInCheck)
        rows.all = []
        clock.pass(100)
        probe.add("row")
        #expect(rows.all == ["100.00 row"])
        // A check that begins and fails doesn't make it longer.
        module.state.withLock { $0.failure = HearingCheckError.interrupted }
        await check.begin(sound, .earbuds, call: .none)
        clock.pass(isLater ? 484.75 : 499.75)
        await probe.look()
        #expect(study.plays.withLock { $0 })
        clock.pass(0.25)
        await probe.look()
        #expect(!study.plays.withLock { $0 })
    }

    /// While the check or the comparison is being ended.
    @Test func aStopBeforeTheStudySoundIsCalledEndsItsStart() async throws {
        probe.beforePlay = { [probe] in await probe.stop() }
        await #expect(throws: CancellationError.self) {
            try await probe.start(sound, .alone, from: "a test")
        }
        #expect(study.starts.withLock { $0 } == 0)
        #expect(rows.all.last == "0.00 the start is dropped")
    }

    @Test func aCheckDropsAStartThatIsOnItsWay() async throws {
        probe.startLater(sound, .alone, from: "a test")
        await check.begin(sound, .earbuds, call: .none)
        #expect(!probe.isCountingDown)
    }

    @Test func aTapWithoutALevelIsRecorded() async throws {
        await check.begin(sound, .earbuds, call: .none)
        await check.heard()
        #expect(rows.all.last == "0.00 heard, but no level: notRunning, Headphones")
        #expect(check.level == nil && !check.isRunning)
    }

    @Test func aCancelStartsTheCountAnew() async throws {
        await check.begin(sound, .earbuds, call: .none)
        clock.pass(40)
        await check.cancel()
        #expect(rows.all.last == "0.00 cancel called")
        #expect(module.state.withLock { $0.cancels } == 1)
    }

    /// The same button stops both.
    @Test func aCancelWithoutACheckLeavesTheCountOfTheStudySound() async throws {
        clock.pass(40)
        await check.cancel()
        probe.add("row")
        #expect(rows.all == ["40.00 row"])
        #expect(module.state.withLock { $0.cancels } == 1)
    }

    @Test func aForgottenCheckEnds() async throws {
        await check.begin(sound, .earbuds, call: .none)
        clock.pass(CheckProbe.longestRun - 1)
        await check.look()
        #expect(module.state.withLock { $0.cancels } == 0)
        clock.pass(1)
        await check.look()
        #expect(module.state.withLock { $0.cancels } == 1)
        #expect(rows.all.last == "0.00 10 minutes are over: S4 ends the check")
    }
}

/// S4 has copies of what the module doesn't show. They must stay the same.
@Suite(.serialized) struct CopyTests {
    @Test(arguments: [
        ["Speaker"], ["Receiver"], ["Headphones"], ["BluetoothA2DPOutput"], ["BluetoothLE"],
        ["USBAudio"], [], ["Speaker", "Headphones"],
    ])
    func theRiseFollowsTheSameRule(outputs: [String]) {
        let isOwnSpeaker =
            !outputs.isEmpty && outputs.allSatisfy { AudioOutput(type: $0, id: "").isBuiltIn }
        #expect(RiseRule.isOwnSpeaker(outputs) == isOwnSpeaker)
        let distances = [0, 0.1, 0.5, 1, 2, 3, 100, -1, .infinity, .nan]
        let sources = [SoundSource.earbuds] + distances.map { .speaker(distanceMeters: $0) }
        for source in sources {
            let rise = SoundRise(
                top: HearingFade.top,
                slowFrom: DBFS(value: HearingFade.audibleLevel(of: source)),
                slowFromInHeadphones: DBFS(value: HearingFade.audibleInEarbuds))
            let expected = (isOwnSpeaker ? rise : rise.inHeadphones).slowFrom.value
            #expect(
                abs(RiseRule.slowFrom(source, outputs: outputs) - expected) < 1e-9, "\(source)")
        }
    }

    /// S4 compiles the module's own files. The two types of the same name make the same sound.
    @Test func theSoundIsTheSame() {
        #expect(S4StudyAudio.SignatureCatalog.subjects == NightcueAudio.SignatureCatalog.subjects)
        for sound in S4StudyAudio.SignatureCatalog.subjects + [
            S4StudyAudio.SignatureCatalog.control
        ] {
            let own = S4StudyAudio.SignatureCatalog.samples(for: sound, sampleRate: 48_000)
            let module = NightcueAudio.SignatureCatalog.samples(for: sound, sampleRate: 48_000)
            #expect(own?.isEmpty == false && own == module)
        }
    }

    private struct Settings: Equatable {
        let category: AVAudioSession.Category
        let mode: AVAudioSession.Mode
        let options: UInt
        let buffer: Double
        let input: String?

        init(_ session: AVAudioSession) {
            category = session.category
            mode = session.mode
            options = session.categoryOptions.rawValue
            buffer = session.preferredIOBufferDuration
            input = session.preferredInput?.portType.rawValue
        }
    }

    /// Other settings than either, so that a copy that sets nothing is noticed.
    private static func reset() throws {
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false)
        try? session.setPreferredInput(nil)
        try session.setCategory(.ambient)
        try session.setPreferredIOBufferDuration(0.04)
    }

    private static func compare(_ use: AudioUse, _ copy: Setting.Session) throws -> Settings {
        let session = AVAudioSession.sharedInstance()
        let phone = PhoneAudio(notifications: NotificationCenter(), permission: { .granted })
        try reset()
        _ = try phone.activate(use)
        let module = Settings(session)
        phone.deactivate()
        try reset()
        try SessionCopy.activate(copy)
        let own = Settings(session)
        try reset()
        #expect(own == module)
        return module
    }

    @Test func theSessionsAreTheSame() throws {
        #expect(try Self.compare(.hearingCheck, .night).category == .playAndRecord)
        #expect(try Self.compare(.study, .study).category == .playback)
    }

    private static var hasBuiltInMicrophone: Bool {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord)
        return session.availableInputs?.contains { $0.portType == .builtInMic } == true
    }

    /// Skipped, and so named in the report, where there is nothing to compare.
    @Test(.enabled("this phone has no built-in microphone") { Self.hasBuiltInMicrophone })
    func thePreferredInputIsTheSame() throws {
        #expect(try Self.compare(.hearingCheck, .night).input == "MicrophoneBuiltIn")
    }
}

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
        var duringCancel: (@Sendable () async -> Void)?
        /// Whichever call comes last decides, as in the module.
        var isRising = false
    }
    let state = Mutex(State())

    func begin(signature: SignatureID, source: SoundSource) async throws {
        await state.withLock { $0.duringBegin }?()
        try state.withLock {
            $0.begins.append((signature, source))
            if let failure = $0.failure { throw failure }
            $0.isRising = true
        }
    }
    func heard() async throws -> DBFS {
        guard let level = state.withLock({ $0.level }) else { throw HearingCheckError.notRunning }
        return DBFS(value: level)
    }
    func cancel() async {
        await state.withLock { $0.duringCancel }?()
        state.withLock {
            $0.cancels += 1
            $0.isRising = false
        }
    }
}

private final class PretendStudySound: StudySoundPlayer {
    let plays = Mutex(false)
    let starts = Mutex(0)
    let duringStart = Mutex<(@Sendable () async -> Void)?>(nil)
    func start(signature: SignatureID, mode: ListeningMode) async throws {
        await duringStart.withLock { $0 }?()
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
            record: { [rows] moment, text in
                switch moment {
                case .seconds(let time):
                    rows.all.append("\(CheckProbe.number(time, digits: 2)) \(text)")
                case .duringCheck: rows.all.append("\(moment) \(text)")
                }
            })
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

    /// Time passes in small steps, so that every look comes at its time.
    private func pass(_ seconds: Double) async throws {
        for _ in 0..<Int((seconds * 10).rounded()) {
            clock.pass(0.1)
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    /// Holds a call until `open`.
    private final class Hold: Sendable {
        private let isOpen = Mutex(false)
        private let reached = Mutex(false)
        var isReached: Bool { reached.withLock { $0 } }
        func open() { isOpen.withLock { $0 = true } }
        func wait() async {
            reached.withLock { $0 = true }
            while !isOpen.withLock({ $0 }) { try? await Task.sleep(for: .milliseconds(2)) }
        }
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

    /// In the record once the check has ended without a level.
    @Test func theOutputsAreReadFiveTimes() async throws {
        await check.begin(sound, .earbuds, call: .none)
        rows.all = []
        for step in [0, 0.1, 0.4, 1.5, 3] {
            clock.pass(step)
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(rows.all.isEmpty)
        await check.cancel()
        #expect(
            rows.all == [
                "0.00 0.00 s after begin: Headphones, input none",
                "0.00 0.10 s after begin: Headphones, input none",
                "0.00 0.50 s after begin: Headphones, input none",
                "0.00 2.00 s after begin: Headphones, input none",
                "0.00 5.00 s after begin: Headphones, input none",
                "0.00 cancel called",
            ])
    }

    @Test func aBeginThatThrowsSaysWhy() async throws {
        module.state.withLock { $0.failure = HearingCheckRefusal.unsuitableOutput }
        await check.begin(sound, .earbuds, call: .on)
        #expect(
            rows.all.last == "0.00 begin threw after 0.00 s: unsuitableOutput, call on, Headphones")
        #expect(!check.isRunning && !probe.isInCheck)
    }

    /// All that S4 writes about a check, with something of everything that can happen in it.
    private func rowsOfACheck(risingFor seconds: Double, level: Double) async throws -> [String] {
        module.state.withLock { $0.level = level }
        await probe.look()
        await check.begin(sound, .earbuds, call: .none)
        probe.add("NOTICE at the beginning")
        probe.noteLock()
        try await wait { rows.all.contains { $0.contains("iPhone locked") } }
        try await pass(seconds)
        await probe.look()
        probe.add("NOTICE at the end")
        await check.heard()
        clock.pass(1)
        probe.add("NOTICE afterwards")
        for _ in 0..<60 {
            await probe.look()
            clock.pass(0.25)
        }
        #expect(check.level == level, "the screen shows it")
        return rows.all
    }

    /// Whenever the tap comes, the record is the same, but for the part of the rise.
    @Test func theRecordDoesNotTellWhenTheTapCame() async throws {
        let early = try await rowsOfACheck(risingFor: 1.5, level: -73.5)
        let late = try await CheckProbeTests().rowsOfACheck(risingFor: 63, level: -41.5)
        #expect(early.contains("0.00 heard in the fast part, the first check like this"))
        #expect(early.contains("during the check NOTICE at the beginning"))
        #expect(early.contains("during the check iPhone locked"))
        #expect(early.contains("1.00 NOTICE afterwards"))
        #expect(!early.contains { $0.contains("after begin") || $0.contains("after the lock") })
        // The app's looks were further apart than 2 s, which has no number either.
        let lateRows = late.filter {
            $0 != "during the check no look for a while: the app slept or was held up"
        }
        #expect(
            early.map { $0.replacingOccurrences(of: "fast", with: "slow") } == lateRows)
        #expect(!(early + late).contains { $0.contains("73.5") || $0.contains("41.5") })
    }

    /// The end of the 15 s would tell when the tap came. So the press ends the check.
    @Test func aStartIn15SecondsEndsTheCheckWhenItIsPressed() async throws {
        probe.whenPressed = { [check] in check.cancelNow() }
        module.state.withLock { $0.level = -47 }
        await check.begin(sound, .earbuds, call: .none)
        try await pass(6)
        probe.startLater(sound, .alone, from: "a test")
        #expect(!check.isRunning && !probe.isInCheck, "at once")
        try await pass(3)
        await check.heard()
        try await wait { module.state.withLock { $0.cancels } == 1 }
        try await pass(12)
        try await wait { study.starts.withLock { $0 } == 1 }
        #expect(!rows.all.contains { $0.contains("heard") } && check.level == nil)
        #expect(rows.all.contains("0.00 start in 15 s asked for"))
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
            await check.heard()
        }
        // Another output is another kind of check.
        rows.outputs = ["Speaker"]
        module.state.withLock { $0.level = -70 }
        await check.begin(sound, .one, call: .none)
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

    /// What iOS did isn't lost, but how many looks there were would tell when a tap came, also one without a level.
    @Test(arguments: [true, false]) func onlyACheckWithoutATapKeepsItsLooks(isTapped: Bool)
        async throws
    {
        await check.begin(sound, .earbuds, call: .none)
        try await Task.sleep(for: .milliseconds(100))
        if isTapped { await check.heard() } else { await check.cancel() }
        #expect(rows.all.contains("0.00 0.00 s after begin: Headphones, input none") == !isTapped)
        #expect(rows.all.contains { $0.contains("after begin") } == !isTapped)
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

    /// Otherwise it would rise, and S4 wouldn't know. The cancel comes to the module first, and so ends nothing yet.
    @Test(arguments: [true, false]) func aCancelMayOvertakeTheBegin(isTap: Bool) async throws {
        let hold = Hold()
        module.state.withLock { $0.duringBegin = { await hold.wait() } }
        let begin = Task { await check.begin(sound, .earbuds, call: .none) }
        try await wait { hold.isReached }
        if isTap { await check.heard() } else { await check.cancel() }
        #expect(module.state.withLock { $0.cancels } == 1)
        hold.open()
        await begin.value
        #expect(module.state.withLock { $0.cancels == 2 && !$0.isRising })
        #expect(!check.isRunning && !probe.isInCheck)
        #expect(rows.all.contains("0.00 tapped before begin returned") == isTap)
    }

    /// The late end of an older one leaves the newer check alone.
    @Test func aNewerCheckStays() async throws {
        let hold = Hold()
        module.state.withLock { $0.duringBegin = { await hold.wait() } }
        let old = Task { await check.begin(sound, .earbuds, call: .none) }
        try await wait { hold.isReached }
        module.state.withLock { $0.duringBegin = nil }
        await check.begin(sound, .one, call: .none)
        hold.open()
        await old.value
        #expect(module.state.withLock { $0.cancels == 0 && $0.isRising })
        #expect(check.isRunning && probe.isInCheck)
    }

    /// The same for the study sound.
    @Test(arguments: [true, false]) func aStopMayOvertakeTheStart(hasNewerStart: Bool) async throws
    {
        let hold = Hold()
        study.duringStart.withLock { $0 = { await hold.wait() } }
        let start = Task { try? await probe.start(sound, .alone, from: "a test") }
        try await wait { hold.isReached }
        await probe.stop()
        study.duringStart.withLock { $0 = nil }
        if hasNewerStart { try await probe.start(sound, .alone, from: "a test") }
        hold.open()
        _ = await start.value
        #expect(study.plays.withLock { $0 } == hasNewerStart)
    }

    /// The check has ended by itself, which S4 isn't told. The study sound after it has times and 10 minutes of its own.
    @Test(arguments: [false, true]) func aStudySoundAfterACheckIsItsOwn(isLater: Bool) async throws
    {
        probe.whenPressed = { [check] in check.cancelNow() }
        probe.beforePlay = { [check] in await check.cancel() }
        await check.begin(sound, .earbuds, call: .none)
        clock.pass(400)
        await check.look()
        if isLater {
            probe.startLater(sound, .alone, from: "a test")
            clock.pass(15)
            // Until then, the check below would rightly give this start up.
            try await wait { rows.all.contains { $0.contains("start returned") } }
        } else {
            try await probe.start(sound, .alone, from: "a test")
        }
        #expect(module.state.withLock { $0.cancels } > 0)
        #expect(!check.isRunning && !probe.isInCheck)
        rows.all = []
        clock.pass(100)
        probe.add("row")
        // From the press, 15 s before the sound.
        #expect(rows.all == [isLater ? "115.00 row" : "100.00 row"])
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

/// The three parts of S4 together, connected as in the app.
@MainActor struct OneAtATimeTests {
    private final class NoHardware: ComparisonHardware {
        var isMicrophoneAllowed = true
        var isOtherAudioPlaying = false
        var isSounding = false
        var isInputAsWanted = true
        var format = ""
        var outputs = [OutputMemory.Output(type: "Headphones", id: "1")]
        var inputs = "none"
        var plays = 0
        func prepare(_ setting: Setting, _ sound: SignatureID, level: Double) async throws {
            isSounding = true
        }
        func play() { plays += 1 }
        func fadeOut() async {}
        func end() { isSounding = false }
    }

    private let module = PretendCheck()
    private let study = PretendStudySound()
    private let clock = PretendClock()
    private let hardware = NoHardware()
    private let probe: Probe
    private let check: CheckProbe
    private let comparison: Comparison
    private let sound = SignatureID(rawValue: "sig-03")

    init() {
        let clock = clock
        let probe = Probe(
            player: study, now: { clock.now }, sleep: { try await clock.sleep($0) },
            record: { _, _ in })
        self.probe = probe
        check = CheckProbe(
            check: module, probe: probe,
            phone: .init(
                outputs: { "Headphones" }, outputTypes: { ["Headphones"] }, inputs: { "none" },
                isOtherAudioPlaying: { false }, permission: { "granted" }),
            now: { clock.now }, sleep: { try await clock.sleep($0) })
        comparison = Comparison(
            hardware: hardware, describe: { _ in "" }, now: { clock.now },
            sleep: { try await clock.sleep($0) }, add: { _ in })
        OneAtATime.connect(probe, check, comparison)
    }

    private func wait(until isTrue: () -> Bool) async throws {
        for _ in 0..<1_000 where !isTrue() {
            clock.pass(0.01)
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(isTrue())
    }

    /// What is asked for last is there in the end, and nothing else, however quickly one comes after the other.
    @Test(arguments: [0, 1, 2], [0, 1, 2]) func theLastOneWins(old: Int, new: Int) async throws {
        for part in [old, new] {
            Task {
                switch part {
                case 0: try? await probe.start(sound, .alone, from: "a test")
                case 1: await check.begin(sound, .earbuds, call: .none)
                default: await comparison.start(.input, sound)
                }
            }
            await Task.yield()
        }
        try await wait {
            switch new {
            case 0: study.plays.withLock { $0 }
            case 1: probe.isInCheck
            default: hardware.plays > 0
            }
        }
        #expect(check.isRunning == (new == 1))
        #expect(comparison.isRunning == (new == 2))
        if new != 1 { #expect(module.state.withLock { !$0.isRising }) }
        // A check ends the study sound in the module itself, which this pretend one doesn't do.
        if new == 2 { #expect(!study.plays.withLock { $0 }) }
    }

    /// While iOS hangs in the cancel, the 15 s end.
    @Test func aStopCountsAtOnce() async throws {
        await check.begin(sound, .earbuds, call: .none)
        let isOpen = Mutex(false)
        module.state.withLock {
            $0.duringCancel = {
                while !isOpen.withLock({ $0 }) { try? await Task.sleep(for: .milliseconds(2)) }
            }
        }
        probe.startLater(sound, .alone, from: "a test")
        let stop = Task { await OneAtATime.stop(probe, check, comparison) }
        for _ in 0..<1_000 where probe.isCountingDown { await Task.yield() }
        #expect(!probe.isCountingDown, "before iOS has answered")
        clock.pass(15)
        try await Task.sleep(for: .milliseconds(200))
        isOpen.withLock { $0 = true }
        await stop.value
        #expect(study.starts.withLock { $0 } == 0)
        #expect(!check.isRunning && !comparison.isRunning)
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

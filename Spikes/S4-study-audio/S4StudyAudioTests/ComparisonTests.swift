import AVFoundation
import NightcueCore
import Synchronization
import Testing

@testable import S4StudyAudio

private final class PretendClock: Sendable {
    private let time = Mutex(1_000.0)
    var now: Double { time.withLock { $0 } }
    func pass(_ seconds: Double) { time.withLock { $0 += seconds } }
}

/// Always the same numbers for the same start.
private struct PretendRandom: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}

@MainActor private final class PretendHardware: ComparisonHardware {
    private let clock: PretendClock
    var isMicrophoneAllowed = true
    var isOtherAudioPlaying = false
    var isSounding = false
    var outputs = [OutputMemory.Output(type: "Headphones", id: "secret")]
    var inputs = "none"
    var isInputAsWanted = true
    var format = "2 channels, 48000 Hz"
    /// How long iOS needs, in seconds.
    var openingTime = 0.2
    var prepared: [(setting: Setting, level: Double)] = []
    /// When each part began and ended to sound.
    var plays: [Double] = []
    var fades: [Double] = []
    var ends = 0
    var duringPlay: ((Int) -> Void)?
    var duringPrepare: ((Setting) -> Void)?

    init(clock: PretendClock) { self.clock = clock }

    func prepare(_ setting: Setting, _ sound: SignatureID, level: Double) async throws {
        prepared.append((setting, level))
        clock.pass(setting.isInputOpen ? openingTime : 0.05)
        inputs = setting.isInputOpen ? "MicrophoneBuiltIn" : "none"
        isSounding = true
        duringPrepare?(setting)
    }
    func play() {
        plays.append(clock.now)
        duringPlay?(plays.count)
    }
    func fadeOut() async { fades.append(clock.now) }
    func end() {
        ends += 1
        isSounding = false
    }
}

@MainActor private final class Rows {
    var all: [String] = []
}

@MainActor struct ComparisonTests {
    private let clock = PretendClock()
    private let rows = Rows()
    private let hardware: PretendHardware
    private let comparison: Comparison
    private let sound = SignatureID(rawValue: "sig-02")
    private static let open = Setting(session: .night, isInputOpen: true)
    private static let closed = Setting(session: .night, isInputOpen: false)

    init() {
        hardware = PretendHardware(clock: clock)
        let memory = OutputMemory()
        comparison = Comparison(
            hardware: hardware, describe: { memory.describe($0) },
            now: { [clock] in clock.now },
            sleep: { [clock] in
                clock.pass($0)
                await Task.yield()
            },
            order: {
                $0 == .input
                    ? [Self.open, Self.closed, Self.closed, Self.open, Self.open, Self.closed]
                    : $0.settings + $0.settings + $0.settings
            }, add: { [rows] in rows.all.append($0) })
    }

    private func finish() async throws {
        for _ in 0..<1_000 where comparison.isRunning {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(!comparison.isRunning)
    }

    // MARK: The order

    @Test(arguments: ComparisonKind.allCases) func everyPairHasBoth(kind: ComparisonKind) {
        var orders: Set<String> = []
        var hasRepeat = false
        for seed in 0..<200 {
            var random = PretendRandom(state: UInt64(seed))
            let order = kind.order(using: &random)
            #expect(order.count == 6)
            for pair in 0..<3 {
                let both = order[(2 * pair)...(2 * pair + 1)]
                #expect(kind.settings.allSatisfy(both.contains))
            }
            hasRepeat = hasRepeat || order[1] == order[2]
            orders.insert(order.map(\.text).joined())
        }
        #expect(orders.count == 8, "every order comes up")
        #expect(hasRepeat, "sometimes nothing changes")
    }

    @Test func eachKindChangesOneThing() {
        #expect(ComparisonKind.input.settings == [Self.open, Self.closed])
        #expect(
            ComparisonKind.session.settings == [
                Self.closed, Setting(session: .study, isInputOpen: false),
            ])
    }

    // MARK: The course

    /// Also where nothing changes, and also if iOS needs longer than 0.3 s to open the input.
    @Test(arguments: [0.2, 0.7]) func allSilencesAreEquallyLong(openingTime: Double) async throws {
        hardware.openingTime = openingTime
        await comparison.start(.input, sound)
        try await finish()
        #expect(hardware.plays.count == 6 && hardware.fades.count == 6)
        let expected = max(Comparison.shortestSilence, openingTime)
        for (fade, play) in zip(hardware.fades, hardware.plays.dropFirst()) {
            #expect(abs(play - fade - expected) < 1e-6)
        }
        for (play, fade) in zip(hardware.plays, hardware.fades) {
            #expect(abs(fade - play - Comparison.partLength) < 1e-6)
        }
        #expect(!hardware.isSounding)
    }

    @Test func nothingIsRecordedBeforeTheAnswer() async throws {
        await comparison.start(.input, sound)
        #expect(comparison.isHidden)
        try await finish()
        #expect(rows.all.isEmpty && comparison.isAsking && comparison.isHidden)
        #expect(comparison.impressions == Array(repeating: .unsure, count: 5))
        comparison.impressions = [.quieter, .same, .louder, .same, .unsure]
        comparison.save()
        #expect(!comparison.isHidden)
        #expect(
            rows.all == [
                "comparison: input open or closed, sig-02 at -50 dBFS, Debug build",
                "night's session, input open: Headphones (output 1), input in use MicrophoneBuiltIn, 2 channels, 48000 Hz",
                "night's session, input closed: Headphones (output 1), input in use none, 2 channels, 48000 Hz",
                "part 1: night's session, input open, input in use MicrophoneBuiltIn, after 0.30 s of silence",
                "part 2: night's session, input closed, input in use none, after 0.30 s of silence",
                "part 3: night's session, input closed, input in use none, after 0.30 s of silence",
                "part 4: night's session, input open, input in use MicrophoneBuiltIn, after 0.30 s of silence",
                "part 5: night's session, input open, input in use MicrophoneBuiltIn, after 0.30 s of silence",
                "part 6: night's session, input closed, input in use none, after 0.30 s of silence",
                "comparison done",
                "part 1 to 2: changed, heard: quieter",
                "part 2 to 3: nothing changed, heard: same",
                "part 3 to 4: changed, heard: louder",
                "part 4 to 5: nothing changed, heard: same",
                "part 5 to 6: changed, heard: unsure",
            ])
        comparison.save()
        #expect(rows.all.count == 15, "only once")
    }

    @Test(arguments: [("Headphones", -50.0), ("Speaker", -35)])
    func theLevelFitsTheOutput(type: String, level: Double) async throws {
        hardware.outputs = [.init(type: type, id: "secret")]
        await comparison.start(.session, sound)
        try await finish()
        #expect(hardware.prepared.suffix(6).allSatisfy { $0.level == level })
        #expect(hardware.prepared.allSatisfy { $0.level <= PartSound.loudest })
    }

    @Test func aStopEndsItAndTellsWhy() async throws {
        hardware.duringPlay = { [comparison] part in
            if part == 2 { Task { await comparison.stop(because: "the button") } }
        }
        await comparison.start(.input, sound)
        try await finish()
        #expect(hardware.plays.count == 2 && !hardware.isSounding)
        #expect(rows.all.last == "comparison stopped by the button")
        #expect(!comparison.isHidden)
    }

    @Test func theLatestStartWins() async throws {
        hardware.duringPlay = { [comparison, sound] part in
            guard part == 2 else { return }
            for _ in 0..<2 { Task { await comparison.start(.session, sound) } }
        }
        await comparison.start(.input, sound)
        for _ in 0..<1_000 where !comparison.isAsking {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(comparison.isAsking && !comparison.isRunning && !hardware.isSounding)
        let last = hardware.prepared.suffix(6).map(\.setting)
        #expect(last == (0..<3).flatMap { _ in ComparisonKind.session.settings })
    }

    /// Not in the room, if a session moves the sound to the speaker.
    @Test func otherOutputsEndItBeforeTheySound() async throws {
        hardware.duringPrepare = { [hardware] setting in
            hardware.outputs = [
                .init(type: setting.session == .night ? "Speaker" : "Headphones", id: "secret")
            ]
        }
        await comparison.start(.session, sound)
        try await finish()
        #expect(hardware.plays.isEmpty && !hardware.isSounding)
        #expect(rows.all.last == "comparison failed: outputsChanged")
        #expect(rows.all.contains { $0.hasPrefix("study session") && $0.contains("Headphones") })
    }

    @Test func otherOutputsDuringAPartEndIt() async throws {
        hardware.duringPlay = { [hardware] part in
            if part == 3 { hardware.outputs = [.init(type: "Speaker", id: "speaker")] }
        }
        await comparison.start(.input, sound)
        try await finish()
        #expect(hardware.plays.count == 3 && !hardware.isSounding)
        #expect(rows.all.last == "comparison failed: outputsChanged")
    }

    /// Pressed right after Compare, while the other sounds are still being ended.
    @Test func aStopRightAfterTheStartEndsIt() async throws {
        let isHeld = Mutex(true)
        comparison.beforeStart = {
            while isHeld.withLock({ $0 }) { try? await Task.sleep(for: .milliseconds(2)) }
        }
        await comparison.start(.input, sound)
        #expect(comparison.isRunning)
        let stop = Task { await comparison.stop(because: "the button") }
        await Task.yield()
        isHeld.withLock { $0 = false }
        await stop.value
        #expect(!comparison.isRunning && hardware.prepared.isEmpty && hardware.plays.isEmpty)
        #expect(rows.all == ["comparison stopped by the button"])
    }

    /// Compare again, and then Stop, while the first one is being ended.
    @Test func aStopEndsAStartThatWaitsToo() async throws {
        hardware.duringPlay = { [comparison, sound] part in
            guard part == 2 else { return }
            Task { await comparison.start(.session, sound) }
            Task { await comparison.stop(because: "the button") }
        }
        await comparison.start(.input, sound)
        try await finish()
        try await Task.sleep(for: .milliseconds(200))
        #expect(!comparison.isRunning && !comparison.isAsking && hardware.plays.count == 2)
    }

    /// Without samples nobody knows whether the input is open.
    @Test(arguments: [true, false]) func aSilentInputEndsIt(isDuringAPart: Bool) async throws {
        if isDuringAPart {
            hardware.duringPlay = { [hardware] part in hardware.isInputAsWanted = part != 1 }
        } else {
            hardware.isInputAsWanted = false
        }
        await comparison.start(.input, sound)
        try await finish()
        #expect(hardware.plays.count == (isDuringAPart ? 1 : 0) && !hardware.isSounding)
        #expect(rows.all.last == "comparison failed: inputSilent")
    }

    /// Only recorded, as iOS may count S4's own engines.
    @Test func otherAudioDuringAPartIsRecorded() async throws {
        hardware.duringPlay = { [hardware] part in hardware.isOtherAudioPlaying = part == 2 }
        await comparison.start(.input, sound)
        try await finish()
        comparison.save()
        #expect(
            rows.all.filter { $0.contains("other audio") } == [
                "part 2: iOS says that other audio plays"
            ])
    }

    /// The third is the first part: two trials come before it.
    @Test(arguments: [1, 2, 3, 5]) func aStandstillInTheSilenceEndsIt(prepare: Int) async throws {
        hardware.duringPrepare = { [hardware, clock] _ in
            if hardware.prepared.count == prepare { clock.pass(Comparison.longestSilence) }
        }
        await comparison.start(.input, sound)
        try await finish()
        #expect(hardware.prepared.count == prepare)
        #expect(hardware.plays.count == max(0, prepare - 3) && !hardware.isSounding)
        #expect(rows.all.last == "comparison failed: frozen")
    }

    /// Slow is not frozen.
    @Test func aLongPreparationIsAllowed() async throws {
        hardware.openingTime = Comparison.longestSilence - 1
        await comparison.start(.input, sound)
        try await finish()
        #expect(comparison.isAsking && hardware.plays.count == 6)
    }

    /// After the wait too, and not only during it.
    @Test func aStandstillBetweenTwoLooksEndsAPart() async throws {
        hardware.duringPlay = { [clock] part in if part == 2 { clock.pass(1.5) } }
        await comparison.start(.input, sound)
        try await finish()
        #expect(hardware.plays.count == 2 && !hardware.isSounding)
        #expect(rows.all.last == "comparison failed: frozen")
    }

    /// The app stood still, and so nobody knows what was heard.
    @Test func aFrozenPartEndsIt() async throws {
        hardware.duringPlay = { [clock] part in
            guard part == 2 else { return }
            Task { clock.pass(1.5) }
        }
        await comparison.start(.input, sound)
        try await finish()
        #expect(hardware.plays.count == 2 && !hardware.isSounding)
        #expect(rows.all.last == "comparison failed: frozen")
    }

    @Test func anEngineThatStopsEndsIt() async throws {
        hardware.duringPlay = { [hardware] _ in hardware.isSounding = false }
        await comparison.start(.input, sound)
        try await finish()
        #expect(rows.all.last == "comparison failed: engineStopped")
    }

    @Test(arguments: [true, false]) func itDoesNotStart(isAllowed: Bool) async throws {
        hardware.isMicrophoneAllowed = isAllowed
        hardware.isOtherAudioPlaying = isAllowed
        await comparison.start(.input, sound)
        try await finish()
        #expect(hardware.prepared.isEmpty)
        #expect(
            rows.all == [
                "comparison failed: \(isAllowed ? "otherAudio" : "microphoneNotAllowed")"
            ])
    }

    /// Its texts hold types and numbers only.
    @Test func noRowHoldsAnId() async throws {
        await comparison.start(.session, sound)
        try await finish()
        comparison.save()
        #expect(!rows.all.isEmpty && !rows.all.contains { $0.contains("secret") })
    }
}

/// The sound itself.
struct PartSoundTests {
    private func render(_ part: PartSound, _ frames: Int) -> [Float] {
        var output = [Float](repeating: 0.7, count: frames)
        output.withUnsafeMutableBufferPointer { part.render(into: $0) }
        return output
    }

    @Test func itIsSilentUntilItsStartAndAfterItsStop() {
        let part = PartSound(samples: [1], sampleRate: 1_000, level: -20)
        #expect(render(part, 100).allSatisfy { $0 == 0 } && !part.isHeard)
        part.start()
        let sound = render(part, 100)
        #expect(abs((sound.last ?? 0) - 0.1) < 1e-4 && part.isHeard)
        part.stop()
        let end = render(part, 100)
        #expect(end.last == 0 && !part.isHeard)
        // In 50 steps, up and down.
        for (old, new) in zip(sound + end, (sound + end).dropFirst()) {
            #expect(abs(new - old) < 0.0021)
        }
    }

    /// Together they are as loud as one channel would be.
    @Test(arguments: [1, 2, 6]) func theLevelIsSharedAmongTheChannels(count: Int) {
        let part = PartSound(samples: [1], sampleRate: 1_000, level: -20)
        part.start()
        _ = render(part, 100)
        let list = AudioBufferList.allocate(maximumBuffers: count)
        let data = UnsafeMutableBufferPointer<Float>.allocate(capacity: count * 10)
        data.initialize(repeating: 0.7)
        defer {
            data.deallocate()
            free(list.unsafeMutablePointer)
        }
        for channel in 0..<count {
            list[channel] = AudioBuffer(
                mNumberChannels: 1, mDataByteSize: 40,
                mData: data.baseAddress.map { $0 + 10 * channel })
        }
        ComparisonPhone.share(part, frames: 10, among: list)
        #expect(data.allSatisfy { abs($0 - 0.1 / Float(count)) < 1e-4 })
    }

    @Test(arguments: [0.0, -10, 40, .infinity, .nan]) func itIsNeverLouderThanAllowed(level: Double)
    {
        let part = PartSound(samples: [5, -5, .nan], sampleRate: 1_000, level: level)
        part.start()
        #expect(render(part, 500).allSatisfy { abs($0) <= 0.1001 })
    }

    /// Should the app hang.
    @Test func itEndsByItself() {
        let part = PartSound(samples: [1], sampleRate: 1_000, level: -20)
        part.start()
        #expect(render(part, 9_900).last ?? 0 > 0.09)
        #expect(render(part, 300).last == 0)
    }
}

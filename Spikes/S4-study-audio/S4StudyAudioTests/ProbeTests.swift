import Foundation
import NightcueCore
import Synchronization
import Testing

@testable import S4StudyAudio

private final class BenchHardware: AudioHardware {
    struct State {
        var outputs: Set<AudioOutput> = [BenchHardware.speaker]
        /// What the next looks find, before `outputs`.
        var looks: [Set<AudioOutput>] = []
        var handler: (@Sendable (AudioNotice) -> Void)?
        var render: (@Sendable (UnsafeMutableBufferPointer<Float>) -> Void)?
        var isActive = false
        var calls = 0
        var duringActivation: (@Sendable () -> Void)?
        var refuses = false
    }
    static let speaker = AudioOutput(type: "Speaker", id: "hidden-1")
    static let earbuds = AudioOutput(type: "BluetoothA2DPOutput", id: "hidden-2")
    let state = Mutex(State())

    func observe(_ handler: @escaping @Sendable (AudioNotice) -> Void) {
        state.withLock { $0.handler = handler }
    }
    func outputs() -> Set<AudioOutput> {
        state.withLock { $0.looks.isEmpty ? $0.outputs : $0.looks.removeFirst() }
    }
    func activate(_ use: AudioUse) throws -> Double {
        state.withLock {
            $0.calls += 1
            return $0.duringActivation
        }?()
        if state.withLock({ $0.refuses }) { throw NSError(domain: "bench", code: 42) }
        state.withLock { $0.isActive = true }
        return 48_000
    }
    func play(_ render: @escaping @Sendable (UnsafeMutableBufferPointer<Float>) -> Void) throws {
        state.withLock {
            $0.calls += 1
            $0.render = render
        }
    }
    func halt() { state.withLock { $0.render = nil } }
    func deactivate() { state.withLock { $0.isActive = false } }

    func send(_ notice: AudioNotice) { state.withLock { $0.handler }?(notice) }
    func move(to outputs: Set<AudioOutput>, notice: Bool = true) {
        state.withLock { $0.outputs = outputs }
        if notice { send(.outputsMayHaveChanged) }
    }
    var render: (@Sendable (UnsafeMutableBufferPointer<Float>) -> Void)? {
        state.withLock { $0.render }
    }
    var isOff: Bool { state.withLock { $0.render == nil && !$0.isActive } }
}

/// The loudest of the next 50 ms, 0 without an engine.
private func peak(_ render: (@Sendable (UnsafeMutableBufferPointer<Float>) -> Void)?) -> Float {
    guard let render else { return 0 }
    var buffer = [Float](repeating: 0.7, count: 2_400)
    buffer.withUnsafeMutableBufferPointer { render($0) }
    return buffer.map(abs).max() ?? 0
}

/// Nothing here reaches a real output: the hardware is pretend, and time passes only when a test says so.
struct ProbeTests {
    private let hardware = BenchHardware()
    private let probe: Probe
    private let clock = Clock()
    private let rows = Rows()

    private final class Clock: Sendable {
        private let time = Mutex(1_000.0)
        var now: Double { time.withLock { $0 } }
        func advance(to elapsed: Double) { time.withLock { $0 = 1_000 + elapsed } }
    }
    private final class Rows: Sendable {
        private let rows = Mutex<[String]>([])
        func add(_ time: Double, _ text: String) { rows.withLock { $0.append("\(time) \(text)") } }
        var all: [String] { rows.withLock { $0 } }
    }

    init() {
        probe = Probe(
            hardware: hardware, now: { [clock] in clock.now }, ticks: false,
            makeSound: { rate, level in
                try SoundRenderer(
                    samples: [Float](repeating: 0.5, count: 4_800), sampleRate: rate, level: level,
                    loops: true)
            }, record: { [rows] in rows.add($0, $1) })
    }

    private func start(_ mode: Mode = .sound) async throws {
        try await probe.start(mode, level: DBFS(value: -14), from: "a test")
    }
    /// Waits for what is already on the queue.
    private func settle() async { await probe.settle() }

    @Test func makingItTouchesNothing() {
        #expect(hardware.state.withLock { $0.calls } == 0)
        probe.tick()
        #expect(hardware.state.withLock { $0.calls } == 0)
    }

    @Test func silentOnTheSpeakerUntilThereAreHeadphones() async throws {
        try await start()
        #expect(hardware.render != nil)
        #expect(peak(hardware.render) == 0)
        clock.advance(to: 3)
        probe.tick()
        #expect(peak(hardware.render) == 0)
        // Both at once still includes the speaker.
        hardware.move(to: [BenchHardware.speaker, BenchHardware.earbuds])
        await settle()
        #expect(peak(hardware.render) == 0)
        hardware.move(to: [])
        await settle()
        #expect(peak(hardware.render) == 0)
        hardware.move(to: [BenchHardware.earbuds])
        await settle()
        #expect(peak(hardware.render) > 0)
    }

    @Test func headphonesAreAlsoFoundWithoutANotice() async throws {
        try await start()
        hardware.move(to: [BenchHardware.earbuds], notice: false)
        probe.tick()
        #expect(peak(hardware.render) > 0)
    }

    @Test func itGivesUpAfter15Seconds() async throws {
        try await start()
        clock.advance(to: 15)
        // Too late, also if nothing has ticked yet.
        hardware.move(to: [BenchHardware.earbuds])
        await settle()
        #expect(peak(hardware.render) == 0)
        probe.tick()
        await settle()
        #expect(hardware.isOff)
    }

    enum Loss: CaseIterable { case speaker, others, nothing, call, engine, services }

    private func cause(_ loss: Loss) {
        switch loss {
        case .speaker: hardware.move(to: [BenchHardware.speaker])
        case .others: hardware.move(to: [AudioOutput(type: "Headphones", id: "hidden-3")])
        case .nothing: hardware.move(to: [])
        case .call: hardware.send(.interruptionBegan)
        case .engine: hardware.send(.engineHalted)
        case .services: hardware.send(.servicesReset)
        }
    }

    /// Exact zeros in the first buffer after the notice, and never again.
    @Test(arguments: Loss.allCases) func aLossIsSilentAtOnceAndForGood(loss: Loss) async throws {
        hardware.move(to: [BenchHardware.earbuds])
        try await start()
        let render = try #require(hardware.render)
        #expect(peak(render) > 0)
        cause(loss)
        #expect(peak(render) == 0)
        hardware.send(.interruptionEnded)
        hardware.move(to: [BenchHardware.earbuds])
        probe.tick()
        await settle()
        #expect(peak(render) == 0)
        #expect(hardware.isOff)
        clock.advance(to: 60)
        probe.tick()
        await settle()
        #expect(hardware.isOff, "nothing starts by itself")
    }

    @Test(arguments: [Loss.call, .engine, .services])
    func aLossWhileWaitingEndsTheStart(loss: Loss) async throws {
        try await start()
        cause(loss)
        hardware.move(to: [BenchHardware.earbuds])
        await settle()
        #expect(hardware.isOff)
    }

    /// iOS is already on the speaker when the sound goes on, and says so later.
    @Test func headphonesThatGoAtTheLastMoment() async throws {
        try await start()
        hardware.state.withLock { $0.looks = [[BenchHardware.earbuds], [BenchHardware.earbuds]] }
        let render = hardware.render
        probe.tick()
        #expect(peak(render) == 0)
        await settle()
        #expect(hardware.isOff)
    }

    /// Without a single tick: only the engine still runs.
    @Test func theSoundEndsAfter10MinutesWithoutTimers() async throws {
        hardware.move(to: [BenchHardware.earbuds])
        try await start()
        clock.advance(to: 599)
        #expect(peak(hardware.render) > 0)
        clock.advance(to: 600)
        #expect(peak(hardware.render) == 0)
        clock.advance(to: 40_000)
        #expect(peak(hardware.render) == 0)
        probe.tick()
        await settle()
        #expect(hardware.isOff)
    }

    @Test func aStopEndsIt() async throws {
        hardware.move(to: [BenchHardware.earbuds])
        try await start()
        let render = hardware.render
        #expect(peak(render) > 0)
        await probe.stop()
        #expect(hardware.isOff)
        _ = peak(render)
        #expect(peak(render) == 0)
        try await start()
        #expect(peak(hardware.render) > 0)
    }

    @Test func aStopDuringTheActivationCancelsTheStart() async throws {
        hardware.move(to: [BenchHardware.earbuds])
        let stopping = Mutex<Task<Void, Never>?>(nil)
        hardware.state.withLock {
            $0.duringActivation = { [probe, rows] in
                stopping.withLock { $0 = Task { await probe.stop() } }
                for _ in 0..<3_000 where !rows.all.contains(where: { $0.contains("END") }) {
                    Thread.sleep(forTimeInterval: 0.01)
                }
            }
        }
        await #expect(throws: Probe.Ended.self) { try await start() }
        await stopping.withLock { $0 }?.value
        #expect(hardware.isOff)
    }

    @Test func aNewStartSilencesTheOldOne() async throws {
        hardware.move(to: [BenchHardware.earbuds])
        try await start()
        let old = hardware.render
        #expect(peak(old) > 0)
        try await start(.silence)
        #expect(peak(old) == 0)
        #expect(peak(hardware.render) == 0)
    }

    @Test(arguments: [Mode.activation, .silence]) func withoutTheSound(mode: Mode) async throws {
        hardware.move(to: [BenchHardware.earbuds])
        try await start(mode)
        probe.tick()
        #expect((hardware.render != nil) == (mode == .silence))
        #expect(peak(hardware.render) == 0)
        clock.advance(to: 15)
        probe.tick()
        await settle()
        #expect(hardware.isOff)
    }

    @Test func aRefusedActivationPlaysNothing() async throws {
        hardware.state.withLock { $0.refuses = true }
        await #expect(throws: (any Error).self) { try await start() }
        await settle()
        #expect(hardware.isOff)
        #expect(rows.all.contains { $0.contains("activation failed, code 42") })
    }

    @Test func theRecordHoldsTheSamplesAndNoNames() async throws {
        try await start()
        for time in [0.5, 1, 3, 10] {
            clock.advance(to: time)
            _ = peak(hardware.render)
            probe.tick()
            probe.tick()
        }
        let all = rows.all
        for time in [0.5, 1, 3, 10] {
            #expect(
                all.filter { $0.hasPrefix("\(time) Speaker, engine asks for sound") }.count == 1)
        }
        #expect(all.contains { $0.contains("before activation: Speaker") })
        #expect(all.contains { $0.contains("after activation: Speaker") })
        #expect(!all.contains { $0.contains("hidden") })
    }

    /// The signature itself, as the app plays it.
    @Test func theRealSoundIsHeard() throws {
        let sound = try Probe.signature(sampleRate: 48_000, level: DBFS(value: 0))
        var loudest: Float = 0
        for _ in 0..<40 { loudest = max(loudest, peak { sound.render(into: $0) }) }
        #expect(loudest > 0.05 && loudest <= 1)
    }
}

@MainActor struct RecordTests {
    @Test func rowsSurviveARelaunchOutsideBackups() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "record.txt")
        let record = Record(file: file)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        record.add(0, "one", phone: "locked")
        record.add(0.517, "two", phone: "unlocked")
        #expect(!record.hasTrouble)
        #expect(Record(file: file).rows == ["0.00 s  one  [locked]", "0.52 s  two  [unlocked]"])
        #expect(
            try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
                == true)
        record.delete()
        #expect(record.rows.isEmpty && !FileManager.default.fileExists(atPath: file.path))
        record.add(1, "three", phone: "locked")
        #expect(Record(file: file).rows.count == 1)
    }
}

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
        var plays = 0
        var rate = 48_000.0
        var duringActivation: (@Sendable () -> Void)?
        var refuses = false
        /// So many activations, and then so many engines, fail.
        var failedActivations = 0
        var failedPlays = 0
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
        let fails = state.withLock { state in
            defer { state.failedActivations = max(0, state.failedActivations - 1) }
            return state.refuses || state.failedActivations > 0
        }
        if fails { throw NSError(domain: "bench", code: 42) }
        state.withLock { $0.isActive = true }
        return state.withLock { $0.rate }
    }
    func play(_ render: @escaping @Sendable (UnsafeMutableBufferPointer<Float>) -> Void) throws {
        try state.withLock {
            $0.calls += 1
            $0.plays += 1
            guard $0.failedPlays == 0 else {
                $0.failedPlays -= 1
                throw NSError(domain: "bench", code: 43)
            }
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
    private let rates = Rates()

    private final class Clock: Sendable {
        private let time = Mutex(1_000.0)
        var now: Double { time.withLock { $0 } }
        func advance(to elapsed: Double) { time.withLock { $0 = 1_000 + elapsed } }
        func advance(by seconds: Double) { time.withLock { $0 += seconds } }
    }
    private final class Rows: Sendable {
        private let rows = Mutex<[String]>([])
        func add(_ time: Double, _ text: String) { rows.withLock { $0.append("\(time) \(text)") } }
        var all: [String] { rows.withLock { $0 } }
    }

    /// Makes a constant sound, higher for the lower rate, so that a test can tell which one it hears.
    private final class Rates: Sendable {
        private struct State {
            var all: [Double] = []
            var during: (@Sendable () throws -> Void)?
        }
        private let state = Mutex(State())
        var all: [Double] { state.withLock { $0.all } }

        /// Runs once, while the next sound is being made.
        func during(_ body: @escaping @Sendable () throws -> Void) {
            state.withLock { $0.during = body }
        }

        func sound(rate: Double, level: DBFS) throws -> SoundRenderer {
            let during = state.withLock { state in
                state.all.append(rate)
                defer { state.during = nil }
                return state.during
            }
            try during?()
            return try SoundRenderer(
                samples: [Float](repeating: Self.sample(rate), count: 4_800), sampleRate: rate,
                level: level, loops: true)
        }

        private static func sample(_ rate: Double) -> Float { rate == 24_000 ? 1 : 0.5 }

        func heard(_ render: (@Sendable (UnsafeMutableBufferPointer<Float>) -> Void)?) -> Double {
            peak(render) > 0.75 * Levels.gain(of: DBFS(value: -14)) ? 24_000 : 48_000
        }
    }

    init() {
        probe = Probe(
            hardware: hardware, now: { [clock] in clock.now }, ticks: false,
            makeSound: { [rates] in try rates.sound(rate: $0, level: $1) },
            record: { [rows] in rows.add($0, $1) })
    }

    private func start(_ mode: Mode = .sound) async throws {
        try await probe.start(mode, level: DBFS(value: -14), from: "a test")
    }
    /// Lets the time pass that the same headphones must be there.
    private func waitForSteadyHeadphones() async {
        await settle()
        probe.tick()
        clock.advance(by: 0.51)
        probe.tick()
    }
    private func startHeard() async throws {
        try await start()
        await waitForSteadyHeadphones()
    }
    /// Lets the time pass until a new engine is due, and waits for it.
    private func waitForNewEngine() async {
        clock.advance(by: 0.31)
        probe.tick()
        await settle()
    }
    private var plays: Int { hardware.state.withLock { $0.plays } }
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
        clock.advance(by: 0.4)
        probe.tick()
        #expect(peak(hardware.render) == 0, "not steady yet")
        // Gone and back again counts from the start.
        hardware.move(to: [BenchHardware.speaker])
        hardware.move(to: [BenchHardware.earbuds])
        clock.advance(by: 0.4)
        probe.tick()
        #expect(peak(hardware.render) == 0, "not steady yet")
        clock.advance(by: 0.11)
        probe.tick()
        #expect(peak(hardware.render) > 0)
    }

    @Test func headphonesAreAlsoFoundWithoutANotice() async throws {
        try await start()
        hardware.move(to: [BenchHardware.earbuds], notice: false)
        await waitForSteadyHeadphones()
        #expect(peak(hardware.render) > 0)
    }

    @Test func itGivesUpAfter15Seconds() async throws {
        try await start()
        clock.advance(to: 14.4)
        hardware.move(to: [BenchHardware.earbuds])
        clock.advance(to: 15)
        // Steady by now, but too late, also if nothing has ticked yet.
        hardware.send(.outputsMayHaveChanged)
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
        try await startHeard()
        let render = try #require(hardware.render)
        #expect(peak(render) > 0)
        cause(loss)
        #expect(peak(render) == 0)
        hardware.send(.interruptionEnded)
        hardware.move(to: [BenchHardware.earbuds])
        probe.tick()
        await settle()
        #expect(peak(render) == 0)
        if [.call, .engine, .services].contains(loss) {
            #expect(hardware.isOff, "without any time passing")
        }
        clock.advance(to: 60)
        probe.tick()
        await settle()
        #expect(hardware.isOff, "nothing starts by itself")
    }

    @Test(arguments: [Loss.call, .services])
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
        hardware.move(to: [BenchHardware.earbuds])
        await settle()
        clock.advance(by: 0.6)
        // The look of the tick, and the one before the sound goes on.
        hardware.state.withLock {
            $0.outputs = [BenchHardware.speaker]
            $0.looks = [[BenchHardware.earbuds], [BenchHardware.earbuds]]
        }
        let render = hardware.render
        probe.tick()
        #expect(peak(render) == 0)
        #expect(rows.all.contains { $0.contains("END outputs changed") })
        clock.advance(by: 2)
        probe.tick()
        #expect(peak(render) == 0)
        #expect(hardware.isOff)
    }

    /// Without a single tick: only the engine still runs.
    @Test func theSoundEndsAfter10MinutesWithoutTimers() async throws {
        hardware.move(to: [BenchHardware.earbuds])
        try await startHeard()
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
        try await startHeard()
        let render = hardware.render
        #expect(peak(render) > 0)
        await probe.stop()
        #expect(hardware.isOff)
        _ = peak(render)
        #expect(peak(render) == 0)
        try await startHeard()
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
        try await startHeard()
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
                all.filter { $0.hasPrefix("\(time) at \(time) s: Speaker, engine asks for sound") }
                    .count == 1)
        }
        #expect(all.contains { $0.contains("before activation: Speaker") })
        #expect(all.contains { $0.contains("after activation: Speaker") })
        #expect(!all.contains { $0.contains("hidden") })
    }

    /// Waits for the sound that is made after a restart, off the queue.
    private func waitUntil(_ isTrue: () -> Bool) async throws {
        for _ in 0..<1_000 where !isTrue() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isTrue())
    }

    @Test func aHaltInTheWaitBringsANewEngineForTheNewRate() async throws {
        try await start()
        hardware.state.withLock { $0.rate = 24_000 }
        hardware.send(.engineHalted)
        await settle()
        clock.advance(by: 0.2)
        probe.tick()
        #expect(plays == 1, "not at once")
        await waitForNewEngine()
        #expect(plays == 2)
        #expect(peak(hardware.render) == 0, "still on the speaker")
        try await waitUntil { rates.all == [48_000, 24_000] }
        await settle()
        #expect(peak(hardware.render) == 0, "still on the speaker")
        hardware.move(to: [BenchHardware.earbuds])
        await waitForSteadyHeadphones()
        #expect(peak(hardware.render) > 0)
        #expect(rows.all.contains { $0.contains("engine halted while silent, new engine 1 of 5") })
    }

    /// The new sound takes long, and there are headphones. The old one is ready, or is still being made when
    /// the engine halts.
    @Test(arguments: [false, true])
    func aSoundForAnOldRateIsNeverHeard(isReady: Bool) async throws {
        let isLetGo = DispatchSemaphore(value: 0)
        let halt: @Sendable () -> Void = { [hardware, rates] in
            rates.during { _ = isLetGo.wait(timeout: .now() + 60) }
            hardware.state.withLock { $0.rate = 24_000 }
            hardware.send(.engineHalted)
        }
        if !isReady { rates.during(halt) }
        try await start()
        if isReady { halt() }
        hardware.move(to: [BenchHardware.earbuds])
        await waitForNewEngine()
        await waitForSteadyHeadphones()
        #expect(plays == 2)
        #expect(peak(hardware.render) == 0)
        isLetGo.signal()
        try await waitUntil {
            probe.tick()
            return peak(hardware.render) > 0
        }
        #expect(rates.all == [48_000, 24_000])
        #expect(rates.heard(hardware.render) == 24_000)
    }

    /// The time counts for one pair, not for headphones in general.
    @Test func otherHeadphonesInTheWaitCountFromTheStart() async throws {
        hardware.move(to: [BenchHardware.earbuds])
        try await start()
        clock.advance(by: 0.4)
        hardware.move(to: [AudioOutput(type: "Headphones", id: "hidden-3")])
        clock.advance(by: 0.4)
        probe.tick()
        #expect(peak(hardware.render) == 0)
        clock.advance(by: 0.11)
        probe.tick()
        #expect(peak(hardware.render) > 0)
    }

    /// iOS reports the new headphones first, or only a tick sees them, and then the switch halts the engine.
    @Test(arguments: [false, true])
    func headphonesFirstAndThenTheHalt(notice: Bool) async throws {
        try await start()
        hardware.move(to: [BenchHardware.earbuds], notice: notice)
        await settle()
        probe.tick()
        clock.advance(by: 0.1)
        probe.tick()
        #expect(peak(hardware.render) == 0)
        hardware.state.withLock { $0.rate = 24_000 }
        hardware.send(.engineHalted)
        await waitForNewEngine()
        #expect(plays == 2)
        try await waitUntil { rates.all == [48_000, 24_000] }
        clock.advance(by: 0.5)
        try await waitUntil {
            probe.tick()
            return peak(hardware.render) > 0
        }
        #expect(rates.heard(hardware.render) == 24_000)
        #expect(rows.all.filter { $0.contains("headphones there") }.count == 1)
        #expect(!rows.all.contains { $0.contains("END") })
    }

    /// The first new engine isn't activated, the second doesn't start, the third plays.
    @Test func aNewEngineThatFailsIsTriedAgain() async throws {
        try await start()
        hardware.state.withLock {
            $0.failedActivations = 1
            $0.failedPlays = 1
        }
        hardware.send(.engineHalted)
        for _ in 0..<3 { await waitForNewEngine() }
        #expect(plays == 3)
        for number in [1, 2] {
            #expect(
                rows.all.contains {
                    $0.contains(
                        "engine \(number) failed while silent, new engine \(number + 1) of 5")
                })
        }
        hardware.move(to: [BenchHardware.earbuds])
        clock.advance(by: 0.51)
        try await waitUntil {
            probe.tick()
            return peak(hardware.render) > 0
        }
    }

    @Test(arguments: [false, true]) func onlyFailuresEndTheRun(activates: Bool) async throws {
        try await start()
        hardware.state.withLock {
            if activates { $0.failedPlays = 100 } else { $0.failedActivations = 100 }
        }
        hardware.send(.engineHalted)
        for _ in 0..<8 { await waitForNewEngine() }
        #expect(hardware.isOff)
        #expect(hardware.state.withLock { $0.failedPlays + $0.failedActivations } == 95)
        #expect(rows.all.contains { $0.contains("END engine 5 failed") })
    }

    @Test(arguments: [false, true]) func aStopOrACallEndsTheWaitForANewEngine(stops: Bool)
        async throws
    {
        try await start()
        hardware.send(.engineHalted)
        if stops { await probe.stop() } else { hardware.send(.interruptionBegan) }
        await waitForNewEngine()
        #expect(hardware.isOff && plays == 1)
    }

    private struct NoSound: Error {}

    /// The engine halts while its sound is being made, and then the sound can't be made.
    @Test func noSoundForAnOldEngineDoesNotEndTheRun() async throws {
        hardware.move(to: [BenchHardware.earbuds])
        rates.during { [hardware] in
            hardware.send(.engineHalted)
            throw NoSound()
        }
        try await start()
        await waitForNewEngine()
        clock.advance(by: 0.51)
        try await waitUntil {
            probe.tick()
            return peak(hardware.render) > 0
        }
    }

    @Test func noSoundForThePresentEngineEndsTheRun() async throws {
        rates.during { throw NoSound() }
        await #expect(throws: NoSound.self) { try await start() }
        await settle()
        #expect(hardware.isOff)
    }

    /// A late halt of the engine before, while the new run is still activating.
    @Test func aHaltOfAnEarlierRunDoesNotCount() async throws {
        try await start()
        hardware.state.withLock {
            $0.duringActivation = { [hardware] in hardware.send(.engineHalted) }
        }
        try await start()
        for _ in 0..<2 { await waitForNewEngine() }
        #expect(plays == 2)
        #expect(!rows.all.contains { $0.contains("engine halted") })
        hardware.move(to: [BenchHardware.earbuds])
        await waitForSteadyHeadphones()
        #expect(peak(hardware.render) > 0)
    }

    @Test(arguments: [Mode.sound, .silence]) func theSixthHaltEndsTheRun(mode: Mode) async throws {
        try await start(mode)
        for halt in 1...5 {
            hardware.send(.engineHalted)
            await waitForNewEngine()
            #expect(plays == 1 + halt)
        }
        hardware.send(.engineHalted)
        await settle()
        #expect(hardware.isOff)
        hardware.move(to: [BenchHardware.earbuds])
        probe.tick()
        await settle()
        #expect(hardware.isOff && hardware.state.withLock { $0.plays } == 6)
    }

    @Test func noNewEngineAfter15Seconds() async throws {
        try await start()
        clock.advance(to: 15)
        hardware.send(.engineHalted)
        await settle()
        #expect(hardware.isOff && hardware.state.withLock { $0.plays } == 1)
    }

    @Test func aHaltAfterTheSoundWasOnEndsTheRun() async throws {
        hardware.move(to: [BenchHardware.earbuds])
        try await startHeard()
        hardware.send(.engineHalted)
        await settle()
        #expect(hardware.isOff && hardware.state.withLock { $0.plays } == 1)
    }

    /// iOS may report the halt first and the call right after it, in the middle of the new activation.
    @Test func aCallDuringTheRestartEndsTheRun() async throws {
        try await start()
        hardware.state.withLock {
            $0.outputs = [BenchHardware.earbuds]
            $0.duringActivation = { [hardware] in hardware.send(.interruptionBegan) }
        }
        hardware.send(.engineHalted)
        await waitForNewEngine()
        #expect(hardware.isOff && hardware.state.withLock { $0.plays } == 1)
    }

    /// Muted at once, but the engine runs on for a second, so that its own notice comes.
    @Test func theEngineLingersAfterAChangeOfOutputs() async throws {
        hardware.move(to: [BenchHardware.earbuds])
        try await startHeard()
        let render = hardware.render
        hardware.move(to: [BenchHardware.speaker])
        #expect(peak(render) == 0)
        clock.advance(by: 0.9)
        hardware.send(.engineHalted)
        probe.tick()
        await settle()
        #expect(hardware.render != nil && peak(render) == 0)
        #expect(hardware.state.withLock { $0.plays } == 1)
        clock.advance(by: 0.2)
        probe.tick()
        #expect(hardware.isOff)
        #expect(rows.all.filter { $0.contains("END") }.count == 1)
    }

    @Test(arguments: [false, true]) func aStopOrACallDoesNotLinger(stops: Bool) async throws {
        hardware.move(to: [BenchHardware.earbuds])
        try await startHeard()
        hardware.move(to: [BenchHardware.speaker])
        await settle()
        #expect(hardware.render != nil)
        if stops { await probe.stop() } else { hardware.send(.interruptionBegan) }
        await settle()
        #expect(hardware.isOff)
    }

    @Test func aStartWithinThatSecondPlaysOn() async throws {
        hardware.move(to: [BenchHardware.earbuds])
        try await startHeard()
        let old = hardware.render
        hardware.move(to: [AudioOutput(type: "Headphones", id: "hidden-3")])
        clock.advance(by: 0.2)
        try await startHeard()
        #expect(peak(hardware.render) > 0 && peak(old) == 0)
        clock.advance(to: 5)
        probe.tick()
        await settle()
        #expect(peak(hardware.render) > 0)
    }

    @Test func samplesThatAreDueTogetherEachGetARow() async throws {
        try await start()
        clock.advance(to: 3.1)
        probe.tick()
        let samples = rows.all.filter { $0.hasPrefix("3.1") && $0.contains(" at ") }
        #expect(samples.count == 3)
        #expect(samples.filter { $0.contains("LATE") }.count == 2, "not the one at 3 s")
    }

    /// With the probe's own timer, on a clock that runs five times as fast.
    @Test func aRunThatEndsEarlyHasAllItsSamples() async throws {
        let began = ContinuousClock.now
        let now: @Sendable () -> Double = { (ContinuousClock.now - began) / .seconds(1) * 5 }
        let rows = Rows()
        let hardware = BenchHardware()
        let probe = Probe(hardware: hardware, now: now, record: { rows.add($0, $1) })
        try await probe.start(.silence, level: DBFS(value: -14), from: "a test")
        let start = now()
        while now() - start < 0.2 { try await Task.sleep(for: .milliseconds(5)) }
        hardware.send(.interruptionBegan)
        let samples = { rows.all.filter { $0.contains(" at ") } }
        try await waitUntil { samples().count == 4 }
        for (row, time) in zip(samples(), Probe.samples) { #expect(row.contains(" at \(time) s")) }
        #expect(hardware.isOff)
    }

    @Test func theFirstRowNamesTheBuild() async throws {
        try await start()
        let row = try #require(rows.all.first)
        #expect(row.contains("START") && row.contains("Debug build"))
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

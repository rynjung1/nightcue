import Foundation
import NightcueCore
import Synchronization
import Testing

@testable import NightcueAudio

/// The limits of the study player beyond the acceptance tests.
@Suite(.serialized) struct StudyLimitUnitTests {
    private let hardware = BenchHardware()
    private let owner: AudioOwner
    private let player: StudyLoop
    private let sound = SignatureID(rawValue: "sig-01")

    init() {
        owner = AudioOwner(hardware: hardware)
        player = StudyLoop(owner: owner)
    }

    private func starting() -> Task<Bool, Never> {
        CallThread.call { [player, sound] in
            (try? await player.start(signature: sound, mode: .overMusic)) != nil
        }
    }

    // MARK: The gate and the clock

    private func openGate(until end: ContinuousClock.Instant?) throws -> SoundGate {
        let samples = [Float](repeating: 0.5, count: 48_000)
        let gate = SoundGate(
            try SoundRenderer(
                samples: samples, sampleRate: 48_000, level: DBFS(value: 0), loops: true),
            until: end)
        gate.open()
        return gate
    }
    private func peak(of gate: SoundGate) -> Float {
        var buffer = [Float](repeating: 0.7, count: 480)
        buffer.withUnsafeMutableBufferPointer { gate.render(into: $0) }
        return buffer.map(abs).max() ?? 0
    }

    /// As when iOS froze the app right after the gate was opened.
    @Test func aGateThatIsTooLateGivesNotOneFrame() throws {
        let gate = try openGate(until: .now - .milliseconds(1))
        for _ in 0..<5 { #expect(peak(of: gate) == 0) }
        #expect(!gate.isHeard && !gate.isFading)
    }

    @Test func aSoundThatIsNotKeptEndsAtItsTime() throws {
        let gate = try openGate(until: .now + .milliseconds(200))
        #expect(peak(of: gate) > 0)
        Thread.sleep(forTimeInterval: 0.25)
        #expect(peak(of: gate) == 0)
    }

    /// Whoever is first decides. Otherwise `isPlaying` would be true for a loop that has ended.
    @Test func aSoundThatEndedAtItsTimeIsNotKept() throws {
        let gate = try openGate(until: .now + .milliseconds(100))
        #expect(peak(of: gate) > 0)
        Thread.sleep(forTimeInterval: 0.15)
        #expect(!gate.keep(), "too late, also if no piece has noticed yet")
        #expect(peak(of: gate) == 0)
        #expect(!gate.keep())
        #expect(peak(of: gate) == 0)
    }

    /// Both at the same moment, again and again: it is kept and plays, or it isn't and is silent.
    @Test func keepingAndEndingAgree() throws {
        for _ in 0..<300 {
            let gate = try openGate(until: .now + .microseconds(500))
            let wasKept = Mutex(false)
            let done = DispatchSemaphore(value: 0)
            DispatchQueue.global(qos: .userInteractive).async {
                while !gate.isHeard, gate.wasRendered(within: 0.05) {}
                wasKept.withLock { $0 = gate.keep() }
                done.signal()
            }
            let end = ContinuousClock.now + .milliseconds(2)
            while .now < end { _ = peak(of: gate) }
            done.wait()
            for _ in 0..<3 { _ = peak(of: gate) }
            #expect((peak(of: gate) > 0) == wasKept.withLock { $0 })
        }
    }

    /// Without a break there is time for a fade, and then nothing more.
    @Test func aSoundThatIsHeardAtItsTimeFades() throws {
        let gate = try openGate(until: .now + .milliseconds(100))
        let end = ContinuousClock.now + .milliseconds(300)
        var peaks: [Float] = []
        while .now < end {
            peaks.append(peak(of: gate))
            Thread.sleep(forTimeInterval: 0.002)
        }
        var buffer = [Float](repeating: 0.7, count: 480)
        buffer.withUnsafeMutableBufferPointer { gate.render(into: $0) }
        #expect(buffer.allSatisfy { $0 == 0 } && peaks.last == 0)
        #expect(peaks.contains(0.5))
        // Ends on its own, so an owner that halts now makes no click.
        #expect(!gate.isFading)
    }

    @Test func aSoundThatIsKeptGoesOn() throws {
        let gate = try openGate(until: .now + .milliseconds(200))
        #expect(peak(of: gate) > 0)
        #expect(gate.keep())
        Thread.sleep(forTimeInterval: 0.25)
        #expect(peak(of: gate) > 0)
        #expect(try peak(of: openGate(until: nil)) > 0)
    }

    /// The limit is only for its beginning.
    @Test func aLoopPlaysForLongerThanAStartMayTake() async throws {
        try await player.start(signature: sound, mode: .overMusic)
        try await Task.sleep(for: .seconds(AudioOwner.longestStart + 1))
        #expect(await player.isPlaying)
        #expect(hardware.peak() > 0)
        // A move has a time of its own, however long the loop has played.
        hardware.state.withLock { $0.outputs = [AudioOutput(type: "Headphones", id: "cable")] }
        hardware.send(.outputsMayHaveChanged)
        #expect(await !player.isPlaying)
        try await Task.sleep(for: .seconds(AudioOwner.longestMove))
        #expect(await player.isPlaying)
        #expect(hardware.peak() > 0)
    }

    // MARK: Hangs

    /// iOS doesn't even tell the outputs. The loop from before is silent as soon as the start throws.
    @Test func aStartThatCannotLookSilencesTheOldLoop() async throws {
        try await player.start(signature: sound, mode: .overMusic)
        let look = Gate()
        hardware.state.withLock { $0.duringLook = { look.hold() } }
        await #expect(throws: AudioRefusal.tooSlow) {
            try await player.start(signature: sound, mode: .overMusic)
        }
        #expect(hardware.peak() == 0)
        #expect(await !player.isPlaying)
        look.open()
        try await Task.sleep(for: .milliseconds(200))
        #expect(hardware.isOff)
    }

    /// The sound is out already, but the start isn't done.
    @Test func aStartThatHangsAfterItWasHeardEndsInTime() async throws {
        let gate = Gate()
        hardware.state.withLock {
            $0.duringPlay = { [hardware] in
                // The next look opens the gate, and the one after that hangs.
                hardware.state.withLock {
                    $0.duringLook = { hardware.state.withLock { $0.duringLook = { gate.hold() } } }
                }
            }
        }
        let begin = ContinuousClock.now
        await #expect(throws: AudioRefusal.tooSlow) {
            try await player.start(signature: sound, mode: .overMusic)
        }
        #expect(ContinuousClock.now - begin < .seconds(5))
        #expect(hardware.loudest > 0)
        hardware.forgetSounds()
        hardware.state.withLock { $0.duringPlay = nil }
        gate.open()
        try await Task.sleep(for: .milliseconds(500))
        #expect(hardware.loudest == 0 && hardware.isOff)
        try await player.start(signature: sound, mode: .overMusic)
        #expect(await player.isPlaying)
    }

    /// A question after a change must not get the answer of a look that began before it.
    @Test func aQuestionIsNotAnsweredWithAnOldLook() async throws {
        try await player.start(signature: sound, mode: .overMusic)
        let gate = Gate()
        hardware.state.withLock { $0.duringLook = { gate.hold() } }
        let early = CallThread.call { [player] in await player.isPlaying }
        await gate.isReached()
        // iOS has moved the sound, and hasn't said so.
        hardware.state.withLock { $0.outputs = [AudioOutput(type: "Speaker", id: "speaker")] }
        let late = CallThread.call { [player] in await player.isPlaying }
        gate.open()
        _ = await early.value
        #expect(await !late.value)
    }

    @Test func aClaimDuringAStartThatHangsEnds() async throws {
        let gate = Gate()
        hardware.state.withLock { $0.duringActivation = { gate.hold() } }
        let start = starting()
        await gate.isReached()
        let claim = Task { [owner] in try await owner.claim(.night) }
        try await Task.sleep(for: .milliseconds(200))
        gate.open()
        _ = try await claim.value
        #expect(await !start.value)
        #expect(hardware.loudest == 0 && hardware.isOff)
    }

    /// The other headphones are there, but iOS takes too long to give the audio for them.
    @Test func aMoveThatHangsIsNeverHeard() async throws {
        try await player.start(signature: sound, mode: .overMusic)
        let gate = Gate()
        hardware.state.withLock {
            $0.duringActivation = { gate.hold() }
            $0.outputs = [AudioOutput(type: "BluetoothA2DPOutput", id: "other earbuds")]
        }
        hardware.send(.outputsMayHaveChanged)
        await gate.isReached()
        hardware.forgetSounds()
        try await Task.sleep(for: .seconds(AudioOwner.longestMove))
        let begin = ContinuousClock.now
        await player.stop()
        #expect(ContinuousClock.now - begin < .seconds(1))
        hardware.state.withLock { $0.duringActivation = nil }
        gate.open()
        try await Task.sleep(for: .milliseconds(700))
        #expect(hardware.loudest == 0 && hardware.isOff)
        try await player.start(signature: sound, mode: .overMusic)
    }

    /// The same without a stop: its own time is over.
    @Test func aMoveIsOverAfterItsTimeEvenIfNobodyStopsIt() async throws {
        try await player.start(signature: sound, mode: .overMusic)
        hardware.state.withLock {
            $0.duringActivation = { Thread.sleep(forTimeInterval: AudioOwner.longestMove) }
            $0.outputs = [AudioOutput(type: "Headphones", id: "cable")]
        }
        let halts = hardware.state.withLock { $0.halts.count }
        hardware.send(.outputsMayHaveChanged)
        while hardware.state.withLock({ $0.halts.count }) == halts {
            try await Task.sleep(for: .milliseconds(2))
        }
        hardware.forgetSounds()
        try await Task.sleep(for: .seconds(AudioOwner.longestMove + 0.7))
        #expect(hardware.loudest == 0 && hardware.isOff)
    }

    /// "If it throws, nothing plays" also counts for a start from before that is still on its way.
    @Test func anOlderStartIsOverOnceANewerOneGaveUp() async throws {
        let (activation, look) = (Gate(), Gate())
        hardware.state.withLock { $0.duringActivation = { activation.hold() } }
        let old = starting()
        await activation.isReached()
        hardware.state.withLock { $0.duringLook = { look.hold() } }
        let begin = ContinuousClock.now
        await #expect(throws: AudioRefusal.tooSlow) {
            try await player.start(signature: sound, mode: .overMusic)
        }
        #expect(ContinuousClock.now - begin < .seconds(2), "it knows after 1 s")
        hardware.state.withLock { $0.duringActivation = nil }
        activation.open()
        look.open()
        #expect(await !old.value)
        try await Task.sleep(for: .milliseconds(300))
        #expect(hardware.loudest == 0 && hardware.isOff)
        try await player.start(signature: sound, mode: .overMusic)
        #expect(await player.isPlaying)
    }

    /// Whoever cancels doesn't wait for iOS either.
    @Test func aCancelledStartThatHangsEndsInTime() async throws {
        let gate = Gate()
        hardware.state.withLock { $0.duringActivation = { gate.hold() } }
        let begin = ContinuousClock.now
        let start = Task { [player, sound] in
            try await player.start(signature: sound, mode: .overMusic)
        }
        await gate.isReached()
        start.cancel()
        await #expect(throws: CancellationError.self) { try await start.value }
        #expect(ContinuousClock.now - begin < .seconds(5))
        gate.open()
        try await Task.sleep(for: .milliseconds(300))
        #expect(hardware.loudest == 0 && hardware.isOff)
    }
}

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

    init() async throws {
        owner = AudioOwner(hardware: hardware)
        player = StudyLoop(owner: owner)
        try await Self.waitForFreeThreads()
    }

    /// Other suites start at the same time and can take all of Swift's threads for a minute on a slow machine.
    /// Nothing `async` returns in time then. Waits until new tasks begin at once for 0.5 s.
    static func waitForFreeThreads() async throws {
        var free = 0
        let end = ContinuousClock.now + .seconds(180)
        while free < 10, .now < end {
            let start = ContinuousClock.now
            await Task.detached {}.value
            try await Task.sleep(for: .milliseconds(50))
            free = ContinuousClock.now - start < .milliseconds(150) ? free + 1 : 0
        }
        try #require(free == 10, "Swift's threads were never free, so no time can be measured")
    }

    private func starting() -> Task<Bool, Never> {
        CallThread.call { [player, sound] in
            (try? await player.start(signature: sound, mode: .overMusic)) != nil
        }
    }

    private enum Trial { case done, late }

    /// For tests with a narrow window: on a machine that missed it they say nothing, and begin anew.
    private static func inTime(_ trial: (Self) async throws -> Trial) async throws {
        for _ in 0..<5 { if try await trial(Self()) == .done { return } }
        Issue.record("the machine was late five times")
    }

    // MARK: The gate and the clock

    private func openGate(
        until end: ContinuousClock.Instant?, longestStandstill: Double? = nil, isOpen: Bool = true
    ) throws -> SoundGate {
        let samples = [Float](repeating: 0.5, count: 48_000)
        let gate = SoundGate(
            try SoundRenderer(
                samples: samples, sampleRate: 48_000, level: DBFS(value: 0), loops: true),
            until: end, longestStandstill: longestStandstill)
        if isOpen { gate.open() }
        return gate
    }
    private func peak(of gate: SoundGate) -> Float {
        var buffer = [Float](repeating: 0.7, count: 480)
        buffer.withUnsafeMutableBufferPointer { gate.render(into: $0) }
        return buffer.map(abs).max() ?? 0
    }

    /// Also after a second long gap, and it never counts as fading or as kept.
    @Test func aGateThatStoodStillIsOverForGood() throws {
        let gate = try openGate(until: nil, longestStandstill: 1)
        #expect(peak(of: gate) > 0 && peak(of: gate) > 0)
        #expect(gate.isHeard && gate.keep())
        Thread.sleep(forTimeInterval: 1.05)
        for _ in 0..<5 { #expect(peak(of: gate) == 0) }
        #expect(gate.hasStoodStill && !gate.isFading && !gate.keep())
        #expect(!gate.wasRendered(within: 1), "silence isn't the sound")
        gate.open()
        #expect(peak(of: gate) == 0)
    }

    /// Let out, but not asked for in time.
    @Test func aGateWhoseEngineComesTooLateIsOver() throws {
        let gate = try openGate(until: nil, longestStandstill: 0.3)
        Thread.sleep(forTimeInterval: 0.35)
        #expect(peak(of: gate) == 0 && gate.hasStoodStill && !gate.isHeard)
    }

    /// Before it is let out nothing is over, however long that takes.
    @Test func aClosedGateMayStandStill() throws {
        let gate = try openGate(until: nil, longestStandstill: 1, isOpen: false)
        #expect(peak(of: gate) == 0)
        Thread.sleep(forTimeInterval: 1.05)
        #expect(peak(of: gate) == 0)
        gate.open()
        #expect(peak(of: gate) > 0 && !gate.hasStoodStill)
    }

    /// As for the study sound.
    @Test func aGateWithoutALongestStandstillGoesOn() throws {
        let gate = try openGate(until: nil)
        #expect(peak(of: gate) > 0)
        Thread.sleep(forTimeInterval: 1.2)
        #expect(peak(of: gate) > 0 && !gate.hasStoodStill)
    }

    /// As when iOS froze the app right after the gate was opened.
    @Test func aGateThatIsTooLateGivesNotOneFrame() throws {
        let gate = try openGate(until: .now - .milliseconds(1))
        for _ in 0..<5 { #expect(peak(of: gate) == 0) }
        #expect(!gate.isHeard && !gate.isFading)
    }

    @Test func aSoundThatIsNotKeptEndsAtItsTime() throws {
        let gate = try openGate(until: .now + .seconds(1))
        #expect(peak(of: gate) > 0)
        Thread.sleep(forTimeInterval: 1.05)
        #expect(peak(of: gate) == 0)
    }

    /// Whoever is first decides. Otherwise `isPlaying` would be true for a loop that has ended.
    @Test func aSoundThatEndedAtItsTimeIsNotKept() throws {
        let gate = try openGate(until: .now + .seconds(1))
        #expect(peak(of: gate) > 0)
        Thread.sleep(forTimeInterval: 1.05)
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
        let gate = try openGate(until: .now + .seconds(1))
        let end = ContinuousClock.now + .milliseconds(1_200)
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
        let gate = try openGate(until: .now + .seconds(1))
        #expect(peak(of: gate) > 0)
        #expect(gate.keep())
        Thread.sleep(forTimeInterval: 1.05)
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
        let change = ContinuousClock.now
        hardware.send(.outputsMayHaveChanged)
        let isPlaying = await player.isPlaying
        #expect(!isPlaying || .now - change >= .seconds(AudioOwner.steadyTime))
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
        try await hardware.waitUntilOff()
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
        await expectEnd(within: 5) {
            await #expect(throws: AudioRefusal.tooSlow) {
                try await player.start(signature: sound, mode: .overMusic)
            }
        }
        #expect(hardware.loudest > 0)
        hardware.forgetSounds()
        hardware.state.withLock { $0.duringPlay = nil }
        gate.open()
        try await Task.sleep(for: .milliseconds(500))
        try await hardware.waitUntilOff()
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
        try await hardware.waitUntilOff()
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
        await expectEnd(within: 1) { await player.stop() }
        hardware.state.withLock { $0.duringActivation = nil }
        gate.open()
        try await Task.sleep(for: .milliseconds(700))
        try await hardware.waitUntilOff()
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
        for _ in 0..<1_000 where hardware.state.withLock({ $0.halts.count }) == halts {
            try await Task.sleep(for: .milliseconds(2))
        }
        hardware.forgetSounds()
        try await Task.sleep(for: .seconds(AudioOwner.longestMove + 0.7))
        try await hardware.waitUntilOff()
        #expect(hardware.loudest == 0 && hardware.isOff)
    }

    /// "If it throws, nothing plays" also counts for a start from before that is still on its way.
    @Test func anOlderStartIsOverOnceANewerOneGaveUp() async throws {
        let (activation, look) = (Gate(), Gate())
        hardware.state.withLock { $0.duringActivation = { activation.hold() } }
        let old = starting()
        await activation.isReached()
        hardware.state.withLock { $0.duringLook = { look.hold() } }
        // It knows after 1 s.
        await expectEnd(within: 2) {
            await #expect(throws: AudioRefusal.tooSlow) {
                try await player.start(signature: sound, mode: .overMusic)
            }
        }
        hardware.state.withLock { $0.duringActivation = nil }
        activation.open()
        look.open()
        #expect(await !old.value)
        try await Task.sleep(for: .milliseconds(300))
        try await hardware.waitUntilOff()
        #expect(hardware.loudest == 0 && hardware.isOff)
        try await player.start(signature: sound, mode: .overMusic)
        #expect(await player.isPlaying)
    }

    // MARK: Outputs that iOS doesn't tell

    enum Late: CaseIterable { case same, others }

    /// The loop is lost by then. The same earbuds don't bring it back, but others do, as after any loss.
    @Test(arguments: Late.allCases, [AudioNotice.outputIsGone, .outputsMayHaveChanged])
    func anAnswerAfterTheLimitDecidesNothing(late: Late, notice: AudioNotice) async throws {
        try await player.start(signature: sound, mode: .overMusic)
        let limit =
            notice == .outputIsGone
            ? AudioOwner.longestDoubtAfterLoss : AudioOwner.longestDoubt
        hardware.state.withLock {
            if late == .others { $0.outputs = [AudioOutput(type: "Headphones", id: "cable")] }
            $0.duringLook = { Thread.sleep(forTimeInterval: limit + 0.05) }
        }
        let halts = hardware.state.withLock { $0.halts.count }
        let change = ContinuousClock.now
        hardware.send(notice)
        #expect(hardware.state.withLock { $0.duringLook == nil })
        let isPlaying = await player.isPlaying
        #expect(
            !isPlaying || (late == .others && .now - change >= .seconds(AudioOwner.steadyTime)))
        for _ in 0..<1_000 where hardware.state.withLock({ $0.halts.count }) == halts {
            try await Task.sleep(for: .milliseconds(2))
        }
        try await Task.sleep(for: .seconds(AudioOwner.longestMove))
        if late == .same { try await hardware.waitUntilOff() }
        #expect(await player.isPlaying == (late == .others))
        #expect((hardware.peak() > 0) == (late == .others))
        #expect(hardware.isOff == (late == .same))
    }

    /// The loop has lost its earbuds, and goes on in the cable headphones after 0.1 s more. False if the machine
    /// was so late that it may go on already.
    private func almostMove() async throws -> Bool {
        try await player.start(signature: sound, mode: .overMusic)
        let plays = hardware.state.withLock { state in
            state.outputs = [AudioOutput(type: "Headphones", id: "cable")]
            return state.plays
        }
        hardware.send(.outputsMayHaveChanged)
        // The new engine began after this.
        var before = ContinuousClock.now
        for _ in 0..<1_000 {
            let now = ContinuousClock.now
            guard hardware.state.withLock({ $0.plays }) == plays else { break }
            before = now
            try await Task.sleep(for: .milliseconds(2))
        }
        #expect(hardware.state.withLock { $0.plays } > plays)
        try await Task.sleep(for: .seconds(AudioOwner.steadyTime - 0.1))
        hardware.forgetSounds()
        return .now - before < .seconds(AudioOwner.steadyTime - 0.02)
    }

    /// Sends a notice that gets no answer in time. The look after that one is held by the gate that is returned.
    private func sendWithoutAnswer(_ notice: AudioNotice) async -> Gate {
        let next = Gate()
        hardware.state.withLock {
            $0.duringLook = { [hardware] in
                hardware.state.withLock { $0.duringLook = { next.hold() } }
                Thread.sleep(forTimeInterval: AudioOwner.longestDoubt + 0.05)
            }
        }
        await CallThread.begin { [hardware] in hardware.send(notice) }.value
        return next
    }

    /// The cable goes too, while the look that would let the loop out is still on its way with the old answer.
    /// The look after it hangs, so that nothing else would end the loop.
    @Test(arguments: [AudioNotice.outputIsGone, .outputsMayHaveChanged])
    func anOutdatedAnswerLetsNoMoveOut(notice: AudioNotice) async throws {
        try await Self.inTime { try await $0.letsNoOutdatedAnswerOut(notice) }
    }

    private func letsNoOutdatedAnswerOut(_ notice: AudioNotice) async throws -> Trial {
        guard try await almostMove() else { return .late }
        let old = Gate()
        hardware.state.withLock { $0.duringLook = { old.hold() } }
        await old.isReached()
        hardware.state.withLock { $0.outputs = [AudioOutput(type: "Speaker", id: "speaker")] }
        // Long enough to have the loop let out by the answer that is held.
        try await Task.sleep(for: .milliseconds(150))
        let next = await sendWithoutAnswer(notice)
        old.open()
        await next.isReached()
        try await Task.sleep(for: .milliseconds(200))
        #expect(hardware.loudest == 0)
        next.open()
        try await Task.sleep(for: .seconds(AudioOwner.longestMove))
        #expect(hardware.loudest == 0)
        #expect(await !player.isPlaying)
        #expect(hardware.isOff)
        return .done
    }

    enum Way: CaseIterable { case wait, move }

    /// The cable goes just before the sound comes out in it. The answer from before comes while iOS still has time
    /// to tell the outputs after the notice. The look after it hangs, so that nothing else would end the sound.
    @Test(arguments: Way.allCases)
    func anOlderAnswerLetsNothingOutWhileANoticeWaits(way: Way) async throws {
        try await Self.inTime { try await $0.letsNoOlderAnswerOut(way) }
    }

    private func letsNoOlderAnswerOut(_ way: Way) async throws -> Trial {
        let speaker = AudioOutput(type: "Speaker", id: "speaker")
        var start: Task<Bool, Never>?
        if way == .move {
            guard try await almostMove() else { return .late }
        } else {
            hardware.state.withLock { $0.outputs = [speaker] }
            start = starting()
            for _ in 0..<1_000 where hardware.state.withLock({ $0.plays }) == 0 {
                try await Task.sleep(for: .milliseconds(2))
            }
            let change = ContinuousClock.now
            hardware.state.withLock {
                $0.outputs = [AudioOutput(type: "Headphones", id: "cable")]
            }
            try await Task.sleep(for: .seconds(AudioOwner.steadyTime - 0.1))
            guard .now - change < .seconds(AudioOwner.steadyTime - 0.02) else { return .late }
        }
        let (old, next, asked) = (Gate(), Gate(), Gate())
        hardware.state.withLock { $0.duringLook = { old.hold() } }
        await old.isReached()
        // Long enough to have the sound let out by the answer that is held.
        try await Task.sleep(for: .milliseconds(150))
        hardware.state.withLock {
            $0.outputs = [speaker]
            $0.duringLook = { [hardware] in
                hardware.state.withLock { $0.duringLook = { next.hold() } }
                asked.open()
                Thread.sleep(forTimeInterval: AudioOwner.longestDoubt + 0.05)
            }
        }
        let telling = CallThread.begin { [hardware] in hardware.send(.outputsMayHaveChanged) }
        await asked.isOpened()
        old.open()
        await next.isReached()
        await telling.value
        #expect(hardware.loudest == 0)
        next.open()
        if let start { #expect(await !start.value) }
        try await Task.sleep(for: .seconds(AudioOwner.longestMove))
        #expect(hardware.loudest == 0)
        #expect(await !player.isPlaying)
        #expect(hardware.isOff)
        return .done
    }

    /// Nobody knows whether the cable was there all the time. So it has to stay for the whole time again.
    @Test func aMoveBeginsItsWaitAnewAfterADoubt() async throws {
        try await Self.inTime { try await $0.beginsItsWaitAnew() }
    }

    private func beginsItsWaitAnew() async throws -> Trial {
        guard try await almostMove() else { return .late }
        let next = await sendWithoutAnswer(.outputsMayHaveChanged)
        let answer = ContinuousClock.now
        next.open()
        try await Task.sleep(for: .seconds(AudioOwner.steadyTime - 0.2))
        let loudest = hardware.loudest
        guard .now - answer < .seconds(AudioOwner.steadyTime) else { return .late }
        #expect(loudest == 0)
        for _ in 0..<1_000 where hardware.loudest == 0 {
            try await Task.sleep(for: .milliseconds(2))
        }
        #expect(hardware.loudest > 0)
        // The loop counts as playing only once its engine has come back for the next piece.
        var isPlaying = false
        for _ in 0..<1_000 where !isPlaying {
            isPlaying = await player.isPlaying
            if !isPlaying { try await Task.sleep(for: .milliseconds(2)) }
        }
        #expect(isPlaying)
        return .done
    }

    /// The start is still on its way. A newer look finds its earbuds, so it goes on. Other headphones are no
    /// reason to play there: they could be a loudspeaker in the room.
    @Test(arguments: Late.allCases) func aStartLooksAgainAfterADoubt(late: Late) async throws {
        let gate = Gate()
        hardware.state.withLock { $0.duringActivation = { gate.hold() } }
        let start = Task { [player, sound] in
            (try? await player.start(signature: sound, mode: .overMusic)) != nil
        }
        await gate.isReached()
        hardware.state.withLock {
            $0.duringActivation = nil
            if late == .others { $0.outputs = [AudioOutput(type: "Headphones", id: "cable")] }
            $0.duringLook = { Thread.sleep(forTimeInterval: AudioOwner.longestDoubt + 0.05) }
        }
        await CallThread.begin { [hardware] in hardware.send(.outputsMayHaveChanged) }.value
        gate.open()
        #expect(await start.value == (late == .same))
        #expect((hardware.loudest > 0) == (late == .same))
        // And the next one plays in what is there.
        try await player.start(signature: sound, mode: .overMusic)
        #expect(await player.isPlaying)
    }

    /// The 2 s count from the notice, not from the answer, or from the end of the wait for one. The cable is there
    /// long enough only just after them.
    @Test(arguments: [AudioOwner.longestDoubt - 0.05, AudioOwner.longestDoubt + 0.05])
    func theTimeOfAMoveCountsFromTheNotice(answerTakes delay: Double) async throws {
        try await player.start(signature: sound, mode: .overMusic)
        hardware.state.withLock {
            $0.outputs = [AudioOutput(type: "Speaker", id: "speaker")]
            $0.duringLook = { Thread.sleep(forTimeInterval: delay) }
        }
        let arrival = ContinuousClock.now
        await CallThread.begin { [hardware] in hardware.send(.outputsMayHaveChanged) }.value
        #expect(await !player.isPlaying)
        hardware.forgetSounds()
        try await Task.sleep(
            until: arrival + .seconds(AudioOwner.longestMove - AudioOwner.steadyTime),
            clock: .continuous)
        hardware.state.withLock { $0.outputs = [AudioOutput(type: "Headphones", id: "cable")] }
        try await Task.sleep(for: .seconds(1))
        try await hardware.waitUntilOff()
        #expect(hardware.loudest == 0 && hardware.isOff)
        #expect(await !player.isPlaying)
    }

    enum Look: CaseIterable { case first, last }

    /// The start has asked iOS where it would play, and before the answer comes, a notice gets none in time. That
    /// alone says nothing about the earbuds. The start looks again, and only other outputs end it.
    @Test(arguments: Look.allCases, [Late.same, .others])
    func aDoubtDuringALookIsNoLoss(look: Look, late: Late) async throws {
        let old = Gate()
        hardware.state.withLock { state in
            if look == .first {
                state.duringLook = { old.hold() }
            } else {
                // The next look is the one that lets the sound out.
                state.duringPlay = { [hardware] in
                    hardware.state.withLock { $0.duringLook = { old.hold() } }
                }
            }
        }
        let start = CallThread.begin { [player, sound] in
            (try? await player.start(signature: sound, mode: .overMusic)) != nil
        }
        await old.isReached()
        hardware.state.withLock {
            $0.duringPlay = nil
            if late == .others { $0.outputs = [AudioOutput(type: "Headphones", id: "cable")] }
        }
        let next = await sendWithoutAnswer(.outputsMayHaveChanged)
        #expect(hardware.loudest == 0)
        next.open()
        old.open()
        #expect(await start.value == (late == .same))
        #expect(await player.isPlaying == (late == .same))
        #expect((hardware.loudest > 0) == (late == .same))
    }

    /// From now on a notice comes during every look, and gets no answer in time.
    private static func doubtEveryLook(_ hardware: BenchHardware) {
        hardware.state.withLock {
            $0.duringLook = { [weak hardware] in
                guard let hardware else { return }
                hardware.state.withLock {
                    // The look for the notice.
                    $0.duringLook = { [weak hardware] in
                        if let hardware { doubtEveryLook(hardware) }
                        Thread.sleep(forTimeInterval: AudioOwner.longestDoubt + 0.05)
                    }
                }
                hardware.send(.outputsMayHaveChanged)
            }
        }
    }

    /// It looks again and again, but not for longer than a start may take.
    @Test(arguments: Look.allCases) func aStartDoesNotLookForever(look: Look) async throws {
        if look == .first {
            Self.doubtEveryLook(hardware)
        } else {
            hardware.state.withLock {
                $0.duringPlay = { [weak hardware] in
                    if let hardware { Self.doubtEveryLook(hardware) }
                }
            }
        }
        await expectEnd(within: 5) {
            let start = CallThread.begin { [player, sound] in
                (try? await player.start(signature: sound, mode: .overMusic)) != nil
            }
            #expect(await !start.value)
        }
        #expect(hardware.loudest == 0)
        #expect(await !player.isPlaying)
        // It has given up for good, and iOS answers again.
        hardware.state.withLock {
            $0.duringPlay = nil
            $0.duringLook = nil
        }
        try await Task.sleep(for: .seconds(0.7))
        hardware.state.withLock { $0.duringLook = nil }
        try await hardware.waitUntilOff()
        #expect(hardware.loudest == 0 && hardware.isOff)
        try await player.start(signature: sound, mode: .overMusic)
        #expect(await player.isPlaying)
    }

    /// As when a microphone is plugged in while iOS is a little slow.
    @Test func aSlowAnswerToAHarmlessNoticeEndsNothing() async throws {
        try await Self.inTime { try await $0.staysAfterSlowAnswers() }
    }

    private func staysAfterSlowAnswers() async throws -> Trial {
        try await player.start(signature: sound, mode: .overMusic)
        for _ in 0..<5 {
            hardware.state.withLock { $0.duringLook = { Thread.sleep(forTimeInterval: 0.1) } }
            let start = ContinuousClock.now
            hardware.send(.outputsMayHaveChanged)
            guard .now - start < .seconds(AudioOwner.longestDoubt - 0.05) else { return .late }
            #expect(await player.isPlaying)
        }
        #expect(hardware.state.withLock { $0.plays == 1 && $0.halts.isEmpty })
        #expect(hardware.peak() > 0)
        return .done
    }

    /// A newer look has told by then that nothing has changed.
    @Test func aNewerAnswerSettlesTheDoubt() async throws {
        try await Self.inTime { try await $0.settlesTheDoubt() }
    }

    private func settlesTheDoubt() async throws -> Trial {
        try await player.start(signature: sound, mode: .overMusic)
        let gate = Gate()
        hardware.state.withLock { $0.duringLook = { gate.hold() } }
        let start = ContinuousClock.now
        let telling = CallThread.begin { [hardware] in hardware.send(.outputsMayHaveChanged) }
        await gate.isReached()
        hardware.send(.outputsMayHaveChanged)
        let isLate = .now - start >= .seconds(AudioOwner.longestDoubt - 0.05)
        await telling.value
        gate.open()
        if isLate { return .late }
        #expect(await player.isPlaying)
        #expect(hardware.state.withLock { $0.plays == 1 && $0.halts.isEmpty })
        return .done
    }

    /// Whoever cancels doesn't wait for iOS either.
    @Test func aCancelledStartThatHangsEndsInTime() async throws {
        let gate = Gate()
        hardware.state.withLock { $0.duringActivation = { gate.hold() } }
        await expectEnd(within: 5) {
            let start = Task { [player, sound] in
                try await player.start(signature: sound, mode: .overMusic)
            }
            await gate.isReached()
            start.cancel()
            await #expect(throws: CancellationError.self) { try await start.value }
        }
        gate.open()
        try await Task.sleep(for: .milliseconds(300))
        try await hardware.waitUntilOff()
        #expect(hardware.loudest == 0 && hardware.isOff)
    }
}

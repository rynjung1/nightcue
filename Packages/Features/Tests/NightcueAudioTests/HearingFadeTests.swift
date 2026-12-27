import Foundation
import NightcueCore
import Synchronization
import Testing

@testable import NightcueAudio

/// Calls and notices that meet, and the rise sample by sample. The acceptance tests cover the rest.
@Suite(.serialized) struct HearingFadeTests {
    private let hardware = BenchHardware()
    private let owner: AudioOwner
    private let check: HearingFade
    private let study: StudyLoop
    private let first = SignatureID(rawValue: "sig-01")
    private let second = SignatureID(rawValue: "sig-02")
    private static let speaker = AudioOutput(type: "Speaker", id: "speaker")

    init() async throws {
        owner = AudioOwner(hardware: hardware)
        check = HearingFade(owner: owner)
        study = StudyLoop(owner: owner)
        // A check that isn't asked for its sound for 1 s is over, and most of these tests take time.
        try await StudyLimitUnitTests.waitForFreeThreads()
    }

    /// On its way at once. The error it threw, or nil.
    private func beginning(_ signature: SignatureID) -> Task<(any Error)?, Never> {
        CallThread.call { [check] in
            do {
                try await check.begin(signature: signature, source: .earbuds)
                return nil
            } catch { return error }
        }
    }

    private func expectOffAndFree() async throws {
        #expect(hardware.isOff)
        try await owner.release(owner.claim(.night))
    }

    // MARK: Calls that meet

    /// The new one begins at the bottom, also after a check that has risen.
    @Test func theLatestBeginWins() async throws {
        try await check.begin(signature: first, source: .earbuds)
        hardware.goOn(frames: 4 * 134_400)
        let gate = Gate()
        hardware.state.withLock { $0.duringActivation = { gate.hold() } }
        let old = beginning(first)
        await gate.isReached()
        let new = beginning(second)
        hardware.state.withLock { $0.duringActivation = nil }
        gate.open()
        #expect(await old.value as? HearingCheckError == .notRunning)
        #expect(await new.value == nil)
        #expect(hardware.state.withLock { !$0.hadTwoEngines })
        let level = try await check.heard().value
        // 5 dB/s at most, counted in what was rendered since its engine began, however slow the machine is.
        let longest = Double(hardware.state.withLock { $0.frames }) / 48_000
        #expect(
            level > -80.001 && level < -80 + 5 * longest + 0.1,
            "\(level) after \(longest) s at most")
        try await expectOffAndFree()
    }

    @Test func aCancelEndsABeginOnItsWay() async throws {
        for _ in 0..<20 {
            let begin = beginning(first)
            await check.cancel()
            let error = await begin.value
            // It may have been done already. Either way nothing is left.
            #expect(error == nil || error as? HearingCheckError == .notRunning)
            await #expect(throws: HearingCheckError.notRunning) { try await check.heard() }
            try await expectOffAndFree()
        }
    }

    @Test func aCancelledTaskEndsItsCheck() async throws {
        let gate = Gate()
        hardware.state.withLock { $0.duringActivation = { gate.hold() } }
        let begin = Task { [check, first] in
            try await check.begin(signature: first, source: .earbuds)
        }
        await gate.isReached()
        begin.cancel()
        gate.open()
        await #expect(throws: CancellationError.self) { try await begin.value }
        #expect(hardware.loudest == 0)
        try await expectOffAndFree()
    }

    /// Too early to have heard anything, but no reason to end the check.
    @Test func heardDuringABeginIsRefusedAndChangesNothing() async throws {
        let gate = Gate()
        hardware.state.withLock { $0.duringActivation = { gate.hold() } }
        let begin = beginning(first)
        await gate.isReached()
        await #expect(throws: HearingCheckError.notRunning) { try await check.heard() }
        gate.open()
        #expect(await begin.value == nil)
        _ = try await check.heard()
    }

    enum Event: CaseIterable { case call, servicesReset, earbudsGone, halt }

    @Test(arguments: Event.allCases) func aNoticeDuringABeginEndsIt(event: Event) async throws {
        let happens = { @Sendable [hardware] in
            switch event {
            case .call: hardware.send(.interruptionBegan)
            case .servicesReset: hardware.send(.servicesReset)
            case .earbudsGone:
                hardware.state.withLock { $0.outputs = [Self.speaker] }
                hardware.send(.outputsMayHaveChanged)
            case .halt: hardware.reportHalt()
            }
        }
        hardware.state.withLock { $0.duringPlay = happens }
        let error = await beginning(first).value
        switch event {
        case .call, .servicesReset: #expect(error as? HearingCheckError == .interrupted)
        case .earbudsGone, .halt: #expect(error as? HearingCheckRefusal == .outputsChanged)
        }
        #expect(hardware.loudest == 0)
        try await expectOffAndFree()
    }

    @Test func aNightKeepsItsAudio() async throws {
        let claim = try await owner.claim(.night)
        #expect(await beginning(first).value as? AudioRefusal == .inUse)
        #expect(hardware.state.withLock { $0.activations } == 0)
        await #expect(throws: AudioRefusal.inUse) { try await owner.claim(.night) }
        await owner.release(claim)
        #expect(await beginning(first).value == nil)
    }

    /// A refused claim must not end the check that has the audio.
    @Test func aRefusedClaimLeavesTheCheckAlone() async throws {
        try await check.begin(signature: first, source: .earbuds)
        await #expect(throws: AudioRefusal.inUse) { try await owner.claim(.night) }
        #expect(hardware.peak() > 0)
        _ = try await check.heard()
    }

    @Test func manyCallsAtOnceLeaveNothing() async throws {
        for _ in 0..<15 {
            await withTaskGroup(of: Void.self) { group in
                for number in 0..<9 {
                    group.addTask { [check, study, first, second] in
                        switch number % 4 {
                        case 0: try? await check.begin(signature: first, source: .earbuds)
                        case 1: _ = try? await check.heard()
                        case 2: await check.cancel()
                        default: try? await study.start(signature: second, mode: .alone)
                        }
                    }
                }
            }
            await check.cancel()
            await study.stop()
            #expect(hardware.state.withLock { !$0.hadTwoEngines })
            try await expectOffAndFree()
        }
    }

    // MARK: Hangs

    /// End Night waits for these calls.
    @Test func aCancelEndsABeginThatHangs() async throws {
        let gate = Gate()
        hardware.state.withLock { $0.duringActivation = { gate.hold() } }
        let begin = beginning(first)
        await gate.isReached()
        await expectEnd(within: 1) {
            await check.cancel()
            #expect(await begin.value as? HearingCheckError == .notRunning)
        }
        hardware.state.withLock { $0.duringActivation = nil }
        gate.open()
        try await expectOffAndFreeSoon()
        #expect(hardware.loudest == 0)
        #expect(await beginning(first).value == nil)
    }

    @Test func aCancelledTaskDoesNotWaitForIOS() async throws {
        let gate = Gate()
        hardware.state.withLock { $0.duringActivation = { gate.hold() } }
        let begin = Task { [check, first] in
            try await check.begin(signature: first, source: .earbuds)
        }
        await gate.isReached()
        await expectEnd(within: 1) {
            begin.cancel()
            await #expect(throws: CancellationError.self) { try await begin.value }
        }
        gate.open()
        try await expectOffAndFreeSoon()
        #expect(hardware.loudest == 0)
    }

    @Test func aBeginThatHangsGivesUp() async throws {
        let gate = Gate()
        hardware.state.withLock { $0.duringActivation = { gate.hold() } }
        await expectEnd(within: 5) {
            #expect(await beginning(first).value as? AudioRefusal == .tooSlow)
        }
        gate.open()
        try await expectOffAndFreeSoon()
        #expect(hardware.loudest == 0)
    }

    /// iOS doesn't tell the outputs. The claim must not stay on the way, or no study sound would start.
    @Test func aBeginThatCannotLookLeavesTheAudioFree() async throws {
        let gate = Gate()
        hardware.state.withLock { $0.duringLook = { gate.hold() } }
        #expect(await beginning(first).value as? AudioRefusal == .tooSlow)
        gate.open()
        try await study.start(signature: first, mode: .overMusic)
        #expect(await study.isPlaying)
    }

    /// Nobody knows where the sound was heard, so the level says nothing. It is silent from the tap on.
    @Test func aTapDuringAHangIsRefusedInTime() async throws {
        try await check.begin(signature: first, source: .earbuds)
        let gate = Gate()
        hardware.state.withLock { $0.duringLook = { gate.hold() } }
        let tap = CallThread.call { [check] in try? await check.heard() }
        await gate.isReached()
        try await Task.sleep(for: .milliseconds(50))
        hardware.forgetSounds()
        #expect(hardware.peak() == 0)
        await expectEnd(within: 1) { #expect(await tap.value == nil) }
        gate.open()
        #expect(owner.lastCheckedOutputs == nil)
        try await expectOffAndFreeSoon()
    }

    /// A notice without an answer in time ends a check that is out, but not a `begin`, which looks again.
    @Test func aBeginLooksAgainAfterADoubt() async throws {
        let old = Gate()
        hardware.state.withLock {
            $0.duringPlay = { [hardware] in
                hardware.state.withLock { $0.duringLook = { old.hold() } }
            }
        }
        let begin = beginning(first)
        await old.isReached()
        let sleep: @Sendable () -> Void = {
            Thread.sleep(forTimeInterval: AudioOwner.longestDoubt + 0.05)
        }
        hardware.state.withLock {
            $0.duringPlay = nil
            $0.duringLook = sleep
        }
        await CallThread.begin { [hardware] in hardware.send(.outputsMayHaveChanged) }.value
        old.open()
        #expect(await begin.value == nil)
        #expect(hardware.peak() > 0)
        hardware.state.withLock { $0.duringLook = sleep }
        await CallThread.begin { [hardware] in hardware.send(.outputsMayHaveChanged) }.value
        #expect(hardware.peak() == 0)
        await #expect(throws: HearingCheckError.notRunning) { try await check.heard() }
        try await expectOffAndFreeSoon()
    }

    private func expectOffAndFreeSoon() async throws {
        try await hardware.waitUntilOff()
        try await Task.sleep(for: .milliseconds(300))
        try await expectOffAndFree()
    }

    // MARK: While it runs

    /// iOS also sends notices when nothing has changed. On a speaker that must not silence it.
    @Test func aMereNoticeOnASpeakerChangesNothing() async throws {
        hardware.state.withLock { $0.outputs = [Self.speaker] }
        try await check.begin(signature: first, source: .speaker(distanceMeters: 1))
        hardware.send(.outputsMayHaveChanged)
        #expect(hardware.peak() > 0)
        _ = try await check.heard()
        #expect(owner.lastCheckedOutputs == [Self.speaker])
    }

    /// Otherwise the study sound would be refused until the next check.
    @Test func anEngineThatStandsStillDoesNotKeepTheAudio() async throws {
        try await check.begin(signature: first, source: .earbuds)
        hardware.state.withLock { $0.isStalled = true }
        try await Task.sleep(for: .seconds(AudioOwner.longestStall))
        try await hardware.waitUntilOff()
        #expect(hardware.isOff)
        hardware.state.withLock { $0.isStalled = false }
        try await study.start(signature: first, mode: .overMusic)
    }

    /// Everything that is neither only headphones nor only the phone itself is refused before an engine starts.
    @Test(arguments: [
        ["BluetoothHFP"], ["CarAudio"], ["AirPlay"], ["HDMIOutput"], ["Something new"], [],
        ["Speaker", "CarAudio"], ["Speaker", "BluetoothA2DPOutput"], ["Headphones", "AirPlay"],
    ])
    func otherOutputsAreRefused(types: [String]) async throws {
        hardware.state.withLock {
            $0.outputs = Set(types.map { AudioOutput(type: $0, id: $0) })
        }
        #expect(await beginning(first).value as? HearingCheckRefusal == .unsuitableOutput)
        #expect(hardware.state.withLock { $0.plays } == 0)
        try await expectOffAndFree()
    }

    /// The app shell explains it. An error of iOS itself still means that it refuses the audio.
    @Test func aMissingPermissionIsToldApart() async throws {
        hardware.state.withLock { $0.activationError = HearingCheckRefusal.microphoneNotAllowed }
        #expect(await beginning(first).value as? HearingCheckRefusal == .microphoneNotAllowed)
        #expect(hardware.state.withLock { $0.plays } == 0)
        hardware.state.withLock { $0.activationError = CocoaError(.featureUnsupported) }
        #expect(await beginning(first).value as? HearingCheckError == .interrupted)
        hardware.state.withLock { $0.activationError = nil }
        try await expectOffAndFree()
    }

    enum Meanwhile: CaseIterable { case nothing, call, servicesReset, silentChange, toldChange }

    private func happen(_ event: Meanwhile) {
        switch event {
        case .nothing: break
        case .call: hardware.send(.interruptionBegan)
        case .servicesReset: hardware.send(.servicesReset)
        case .silentChange, .toldChange:
            hardware.state.withLock { $0.outputs = [Self.speaker] }
            if event == .toldChange { hardware.send(.outputsMayHaveChanged) }
        }
    }

    /// No output at all is an output that doesn't fit, unless a call or a reset took it.
    @Test(arguments: [Meanwhile.nothing, .call, .servicesReset])
    func anActivationWithoutAnOutputIsToldApart(event: Meanwhile) async throws {
        hardware.state.withLock {
            $0.duringActivation = { self.happen(event) }
            $0.activationError = PhoneAudioError.noOutput
        }
        let error = await beginning(first).value
        if event == .nothing {
            #expect(error as? HearingCheckRefusal == .unsuitableOutput)
        } else {
            #expect(error as? HearingCheckError == .interrupted)
        }
        #expect(hardware.state.withLock { $0.plays } == 0)
        hardware.state.withLock {
            $0.duringActivation = nil
            $0.activationError = nil
        }
        try await expectOffAndFree()
    }

    /// The engine's start fails: because of other outputs, a call, a missing output, or iOS just refuses.
    @Test(arguments: Meanwhile.allCases, [true, false])
    func aFailedEngineTellsWhy(event: Meanwhile, hasNoOutput: Bool) async throws {
        hardware.state.withLock {
            $0.duringPlay = { self.happen(event) }
            $0.playError =
                hasNoOutput ? PhoneAudioError.noOutput : CocoaError(.featureUnsupported)
        }
        let error = await beginning(first).value
        switch event {
        case .nothing where hasNoOutput:
            #expect(error as? HearingCheckRefusal == .unsuitableOutput)
        case .nothing, .call, .servicesReset:
            #expect(error as? HearingCheckError == .interrupted)
        case .silentChange, .toldChange:
            #expect(error as? HearingCheckRefusal == .outputsChanged)
        }
        #expect(hardware.loudest == 0)
        hardware.state.withLock {
            $0.duringPlay = nil
            $0.playError = nil
        }
        try await expectOffAndFree()
    }

    // MARK: Our own activation

    private static let earbuds = AudioOutput(type: "BluetoothA2DPOutput", id: "earbuds")
    private static let cable = AudioOutput(type: "Headphones", id: "cable")
    enum Told: CaseIterable { case notAtAll, during, tooLate }

    /// The session moves the sound. The check plays where it is afterwards, and rises as fast as fits there.
    @Test(arguments: [[Self.speaker], [Self.earbuds], [Self.cable]], Told.allCases)
    func ourOwnActivationMayMoveTheSound(to outputs: Set<AudioOutput>, told: Told) async throws {
        let isSpeaker = outputs == [Self.speaker]
        hardware.state.withLock {
            $0.outputs = isSpeaker ? [Self.earbuds] : [Self.speaker]
            $0.duringActivation = { [hardware] in
                hardware.state.withLock {
                    $0.outputs = outputs
                    if told == .tooLate {
                        $0.duringLook = {
                            Thread.sleep(forTimeInterval: AudioOwner.longestDoubt + 0.05)
                        }
                    }
                }
                if told != .notAtAll { hardware.send(.outputsMayHaveChanged) }
            }
        }
        try await check.begin(signature: first, source: .speaker(distanceMeters: 3))
        // The same outputs once more are no change.
        hardware.send(.outputsMayHaveChanged)
        hardware.goOn(frames: 4 * 134_400)
        let level = try await check.heard().value
        #expect(isSpeaker ? level > -56 : level < -56, "\(level)")
        #expect(owner.lastCheckedOutputs == outputs)
    }

    /// A notice of our activation still waits for its answer when iOS has told us the outputs.
    @Test func aNoticeOfOurActivationMayBeSlow() async throws {
        let telling = Mutex<Task<Void, Never>?>(nil)
        hardware.state.withLock {
            $0.duringActivation = { [hardware] in
                hardware.state.withLock {
                    $0.outputs = [Self.cable]
                    $0.duringLook = { Thread.sleep(forTimeInterval: 0.15) }
                }
                let task = CallThread.begin { hardware.send(.outputsMayHaveChanged) }
                telling.withLock { $0 = task }
                // Until its look has begun.
                while hardware.state.withLock({ $0.duringLook != nil }) {
                    Thread.sleep(forTimeInterval: 0.001)
                }
            }
        }
        try await check.begin(signature: first, source: .earbuds)
        await telling.withLock { $0 }?.value
        _ = try await check.heard()
        #expect(owner.lastCheckedOutputs == [Self.cable])
    }

    /// Our activation moves the sound, and later something else does, also if no notice says so.
    @Test(arguments: [true, false]) func aLaterChangeEndsTheBegin(isTold: Bool) async throws {
        hardware.state.withLock {
            $0.duringActivation = { [hardware] in
                hardware.state.withLock { $0.outputs = [Self.cable] }
            }
            $0.duringPlay = { [hardware] in
                hardware.state.withLock { $0.outputs = [Self.earbuds] }
                if isTold { hardware.send(.outputsMayHaveChanged) }
            }
        }
        #expect(await beginning(first).value as? HearingCheckRefusal == .outputsChanged)
        #expect(hardware.loudest == 0)
        try await expectOffAndFree()
    }

    /// The earbuds go after the call of `begin` and before our own activation, which may move the sound: the check must
    /// not take the speaker for its work. iOS hasn't answered yet by then, or didn't in time.
    @Test(arguments: [false, true]) func earbudsThatGoBeforeOurActivationEndTheBegin(
        isTooLate: Bool
    ) async throws {
        try await study.start(signature: second, mode: .overMusic)
        let look = Gate()
        let telling = Mutex<Task<Void, Never>?>(nil)
        let (plays, activations) = hardware.state.withLock { state in
            // The study sound's engine halts right before the check's turn.
            state.duringHalt = { [hardware] in
                hardware.state.withLock {
                    $0.outputs = [Self.speaker]
                    $0.duringLook = { look.hold() }
                }
                let task = CallThread.begin { hardware.send(.outputIsGone) }
                telling.withLock { $0 = task }
                // Until its look has begun.
                while hardware.state.withLock({ $0.duringLook != nil }) {
                    Thread.sleep(forTimeInterval: 0.001)
                }
                if isTooLate {
                    Thread.sleep(forTimeInterval: AudioOwner.longestDoubtAfterLoss + 0.2)
                }
            }
            return (state.plays, state.activations)
        }
        #expect(await beginning(first).value as? HearingCheckRefusal == .outputsChanged)
        #expect(hardware.state.withLock { $0.plays == plays && $0.activations == activations })
        look.open()
        await telling.withLock { $0 }?.value
        try await expectOffAndFreeSoon()
        // The speaker that is there now is fine for a new one.
        #expect(await beginning(first).value == nil)
    }

    /// iOS hangs in our own activation, and the outputs change meanwhile.
    @Test func aCancelEndsAnActivationThatMovesTheSound() async throws {
        let gate = Gate()
        hardware.state.withLock { $0.duringActivation = { gate.hold() } }
        let begin = beginning(first)
        await gate.isReached()
        hardware.state.withLock { $0.outputs = [Self.speaker] }
        hardware.send(.outputIsGone)
        await expectEnd(within: 1) {
            await check.cancel()
            #expect(await begin.value as? HearingCheckError == .notRunning)
        }
        gate.open()
        try await expectOffAndFreeSoon()
        #expect(hardware.loudest == 0)
    }

    /// Fast to about -45 dBFS only from the phone's own speaker.
    @Test(arguments: [
        ("Speaker", true), ("Receiver", true), ("BluetoothA2DPOutput", false),
        ("Headphones", false),
    ])
    func onlyTheOwnSpeakerRisesFast(type: String, isFast: Bool) async throws {
        hardware.state.withLock { $0.outputs = [AudioOutput(type: type, id: type)] }
        try await check.begin(signature: first, source: .speaker(distanceMeters: 3))
        // Four times through the loop: about -51 dBFS if it is fast, and -61 if it isn't.
        hardware.goOn(frames: 4 * 134_400)
        let level = try await check.heard().value
        #expect(isFast ? level > -56 : level < -56, "\(level)")
    }

    /// The check was made for the speaker, and would rise too fast in anything else.
    @Test(arguments: ["BluetoothA2DPOutput", "BluetoothHFP"])
    func anOutputThatJoinsRightBeforeTheSoundEndsIt(type: String) async throws {
        hardware.state.withLock { state in
            state.outputs = [Self.speaker]
            state.duringPlay = { [hardware] in
                hardware.state.withLock {
                    $0.outputs.formUnion([AudioOutput(type: type, id: "joins")])
                }
            }
        }
        await #expect(throws: HearingCheckRefusal.outputsChanged) {
            try await check.begin(signature: first, source: .speaker(distanceMeters: 3))
        }
        #expect(hardware.loudest == 0)
        try await expectOffAndFree()
    }

    /// Whoever cancels a task may start a study sound at once.
    @Test func aCancelledTaskLeavesALaterLoopAlone() async throws {
        let gate = Gate()
        hardware.state.withLock { $0.duringLook = { gate.hold() } }
        let begin = CallThread.begin { [check, first] in
            do {
                try await check.begin(signature: first, source: .earbuds)
                return false
            } catch { return error is CancellationError }
        }
        await gate.isReached()
        begin.cancel()
        try await study.start(signature: first, mode: .overMusic)
        gate.open()
        #expect(await begin.value)
        try await Task.sleep(for: .milliseconds(300))
        #expect(await study.isPlaying)
        #expect(hardware.peak() > 0)
    }

    /// The level is known before the engine and the session are gone. Between the tap and the answer about the
    /// outputs, the check also looks after itself, which must not start the clean-up either.
    @Test(arguments: [0, 0.3]) func aSlowCleanUpDoesNotCostTheLevel(answerTakes: Double)
        async throws
    {
        // Half of the tap's time is for the outputs. A machine that makes the answer later than that says nothing.
        for _ in 0..<5 {
            try await check.begin(signature: first, source: .earbuds)
            let took = Mutex(0.0)
            hardware.state.withLock {
                $0.duringHalt = { Thread.sleep(forTimeInterval: 1.5) }
                if answerTakes > 0 {
                    $0.duringLook = {
                        let start = ContinuousClock.now
                        Thread.sleep(forTimeInterval: answerTakes)
                        took.withLock { $0 = start.duration(to: .now) / .seconds(1) }
                    }
                }
            }
            var level: Double?
            await expectEnd(within: 1) { level = try? await check.heard().value }
            if level == nil, took.withLock({ $0 }) > AudioOwner.longestTap / 2 - 0.05 {
                try await expectOffAndFreeSoon()
                continue
            }
            #expect(try #require(level) >= HearingFade.start.value - 0.01)
            #expect(owner.lastCheckedOutputs != nil)
            #expect(hardware.peak() == 0)
            return try await expectOffAndFreeSoon()
        }
        Issue.record("the machine was late five times")
    }

    /// Nobody would hear the check under it, and the level would be too high. iOS sends no notice for this. The
    /// check must not go on once the other app is quiet again either.
    @Test func anotherAppThatBeginsEndsIt() async throws {
        try await check.begin(signature: first, source: .earbuds)
        let halts = hardware.state.withLock { $0.halts.count }
        hardware.state.withLock { $0.isOtherAudioPlaying = true }
        // It asks at least twice a second, and then fades.
        try await expectEnd(within: 0.6) {
            for _ in 0..<1_000 where hardware.state.withLock({ $0.halts.count }) == halts {
                try await Task.sleep(for: .milliseconds(5))
            }
        }
        try await hardware.waitUntilOff()
        hardware.state.withLock { $0.isOtherAudioPlaying = false }
        #expect(hardware.isOff)
        #expect(hardware.peak() == 0)
        await #expect(throws: HearingCheckError.notRunning) { try await check.heard() }
        #expect(owner.lastCheckedOutputs == nil)
        hardware.state.withLock { $0.isOtherAudioPlaying = true }
        hardware.forgetSounds()
        #expect(await beginning(first).value as? HearingCheckError == .interrupted)
        #expect(hardware.loudest == 0)
        try await expectOffAndFree()
    }

    /// It has just ended by itself, and the engine still runs. Nobody can have heard it now, so there is no level.
    @Test func aTapJustAfterTheEndIsRefused() async throws {
        // At the top from the start, so that its end comes soon.
        let rise = SoundRise(
            top: HearingFade.start, slowFrom: HearingFade.start,
            slowFromInHeadphones: HearingFade.start)
        try await owner.startCheck(first, level: HearingFade.start, rise)
        while !hasRested() {}
        await #expect(throws: HearingCheckError.notRunning) { try await check.heard() }
        #expect(owner.lastCheckedOutputs == nil)
        try await expectOffAndFreeSoon()
    }

    /// Whether the sound stays silent for longer than its own rest.
    private func hasRested() -> Bool { hardware.samples(48_000).allSatisfy { $0 == 0 } }

    // MARK: The rise

    @Test func theSlowPartDependsOnTheDistance() {
        let level = { HearingFade.audibleLevel(of: .speaker(distanceMeters: $0)) }
        #expect(HearingFade.audibleLevel(of: .earbuds) == -65)
        #expect(level(1) == -55 && level(2) == -49 && level(0.5) == -61)
        #expect(level(0.01) == -65 && level(1_000) == -35)
        for distance in [0, -1, Double.nan, .infinity, -Double.infinity] {
            #expect(level(distance) == -65)
        }
    }

    /// 1 s of a loud sound and 1 s of rest. The gain is read off at the end of every 10 ms.
    @Test func itRisesInLoudPartsOnlyAndEndsByItself() throws {
        let rate = 48_000
        let samples = (0..<2 * rate).map { $0 < rate ? Float(0.5) : 0.001 }
        let rise = SoundRise(
            top: DBFS(value: -20), slowFrom: DBFS(value: -65),
            slowFromInHeadphones: DBFS(value: -65))
        let sound = try SoundRenderer(
            samples: samples, sampleRate: Double(rate), level: DBFS(value: -80), loops: true,
            rise: rise)
        var levels: [Double] = []
        var buffer = [Float](repeating: 0, count: 480)
        while !sound.isFinished, levels.count < 20_000 {
            buffer.withUnsafeMutableBufferPointer { sound.render(into: $0) }
            guard !sound.isFinished, !sound.hasRunOut else { continue }
            let last = levels.count * 480 + 479
            let gain = Double(buffer[479]) / Double(samples[last % samples.count])
            #expect(abs(20 * log10(gain / sound.lastGain)) < 0.001)
            levels.append(20 * log10(sound.lastGain))
        }
        #expect(sound.hasRunOut)
        let top = try #require(levels.firstIndex { $0 > -20.001 })
        #expect(abs(Double(levels.count - top) / 100 - SoundRise.longestTop) < 0.03)
        #expect(levels.allSatisfy { $0 < -19.999 })
        for index in 1..<top {
            let speed = (levels[index] - levels[index - 1]) * 100
            // 50 ms at both ends of the loud part belong to it or not.
            switch index % 200 {
            case 10..<90:
                #expect(
                    abs(speed - (levels[index - 1] < -65 ? 5 : 1.5)) < 0.2
                        || abs(levels[index] + 65) < 0.06)
            case 110..<190: #expect(abs(speed) < 0.001)
            default: #expect(speed > -0.001 && speed < 5.1)
            }
        }
    }

    /// The window goes across the end of the loop.
    @Test func loudPartsGoAroundTheEnd() {
        let samples = (0..<1_000).map { $0 < 20 ? Float(1) : 0 }
        let loud = SoundRise.loudParts(of: samples, sampleRate: 1_000)
        #expect(loud[0] && loud[30] && loud[980] && !loud[100] && !loud[500])
        #expect(SoundRise.loudParts(of: [], sampleRate: 1_000).isEmpty)
        #expect(!SoundRise.loudParts(of: [0, 0, 0], sampleRate: 1_000).contains(true))
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity, 0, -48_000, 1e300])
    func aRateThatMakesNoSenseIsSilence(rate: Double) throws {
        #expect(SoundRise.loudParts(of: [1, 1], sampleRate: rate) == [false, false])
        let rise = SoundRise(
            top: HearingFade.top, slowFrom: HearingFade.start,
            slowFromInHeadphones: HearingFade.start)
        let renderer = try SoundRenderer(
            samples: [1, 1], sampleRate: rate, level: HearingFade.top, loops: true, rise: rise)
        #expect(renderer.isFinished)
        var output = [Float](repeating: 0.7, count: 480)
        output.withUnsafeMutableBufferPointer { renderer.render(into: $0) }
        #expect(output.allSatisfy { $0 == 0 })
    }

    @Test func headphonesNeverMakeItFaster() {
        for (slowFrom, expected) in [(-46.0, -65.0), (-65, -65), (-80, -80)] {
            let rise = SoundRise(
                top: HearingFade.top, slowFrom: DBFS(value: slowFrom),
                slowFromInHeadphones: DBFS(value: -65))
            #expect(rise.inHeadphones.slowFrom.value == expected)
        }
    }
}

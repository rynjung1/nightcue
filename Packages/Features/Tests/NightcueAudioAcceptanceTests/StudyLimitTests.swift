import Foundation
import NightcueCore
import Synchronization
import Testing

@testable import NightcueAudio

/// One after the other, the hearing check too: listening takes a lot of the processor, and all of them measure times.
@Suite(.serialized) enum StudyPlayerSuites {}

extension StudyPlayerSuites {
    /// Task 7f: the study player never waits without a limit, whatever iOS does. ws1's tracker does one thing at a
    /// time, so one start that hangs would hold up every later stop and the 2-hour limit.
    @Suite(.serialized) struct StudyLimitTests {
        private let hardware = FakeAudioHardware()
        private let player: StudyLoop
        private let failures = Failures()
        private let first = SignatureID(rawValue: "sig-01")
        private let second = SignatureID(rawValue: "sig-02")

        init() async throws {
            player = StudyLoop(owner: AudioOwner(hardware: hardware))
            try await Self.waitForFreeThreads()
        }

        /// Other suites start at the same time and can take all of Swift's threads for a minute on a slow machine.
        /// Nothing `async` returns in time then, whoever wrote it. Waits until new tasks begin at once for 0.5 s.
        /// The first listening also makes all sounds, which takes seconds there. So that comes before.
        static func waitForFreeThreads() async throws {
            Heard.prepare()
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

        private var isSilent: Bool { hardware.render(seconds: 0.5).allSatisfy { $0 == 0 } }

        /// On its way at once, on a thread of its own.
        private func starting(_ signature: SignatureID) -> Task<Bool, Never> {
            OwnThread.call { [player, failures] in
                do {
                    try await player.start(signature: signature, mode: .overMusic)
                    return true
                } catch {
                    failures.add(error)
                    return false
                }
            }
        }

        private func wait(for condition: () -> Bool) async throws {
            let end = ContinuousClock.now + .seconds(2)
            while !condition(), .now < end { try await Task.sleep(for: .milliseconds(5)) }
            #expect(condition(), "starts have failed with: \(failures.all)")
        }

        /// Why starts have thrown. A start that gives up too early is often only a busy machine.
        private final class Failures: Sendable {
            private let texts = Mutex<[String]>([])
            var all: [String] { texts.withLock { $0 } }
            func add(_ error: any Error) { texts.withLock { $0.append("\(error)") } }
        }

        /// The call ends within `rule` seconds. A busy machine may wake everybody late: a timer beside the call shows
        /// by how much, and only that is allowed on top, up to 1 s. It has a thread of its own, so that
        /// a player that blocks Swift's threads doesn't count as a late machine.
        private func expectEnd(
            within rule: Double, sourceLocation: SourceLocation = #_sourceLocation,
            _ call: () async -> Void
        ) async {
            let start = ContinuousClock.now
            // About when the player itself gives up.
            let due = start + .seconds(rule - 0.2)
            let timer = OwnThread.begin {
                try? await Task.sleep(until: due, clock: .continuous)
                return ContinuousClock.now - due
            }
            await call()
            let time = ContinuousClock.now - start
            guard time >= .seconds(rule) else { return timer.cancel() }
            let late = min(await timer.value, .seconds(1))
            #expect(
                time < .seconds(rule) + late, "the machine was late by \(late)",
                sourceLocation: sourceLocation)
        }

        /// How long after `start` the last sound came. Waits until nothing was heard for 0.3 s.
        private func silence(after start: ContinuousClock.Instant) async throws -> Duration {
            let end = start + .seconds(3)
            while .now < end {
                try await Task.sleep(for: .milliseconds(20))
                let last = max(try #require(hardware.lastSounded), start)
                if .now - last > .milliseconds(300) { return last - start }
            }
            return .seconds(3)
        }

        /// iOS answers again. Nothing is left of what was given up, and the next start works.
        private func expectNothingLeftOnceItGoesOn() async throws {
            hardware.goOn()
            try await wait { hardware.soundCount == 0 && !hardware.isActive }
            // Longer than a clean-up or a start that comes late.
            try await Task.sleep(for: .milliseconds(500))
            #expect(hardware.soundCount == 0 && !hardware.isActive)
            #expect(!hardware.hasSounded)
            try await player.start(signature: second, mode: .overMusic)
            #expect(hardware.heard().map(\.signature) == [second])
        }

        @Test(arguments: [FakeAudioHardware.HangingCall.activate, .play, .outputs])
        func aStartEndsInTime(hangingIn call: FakeAudioHardware.HangingCall) async throws {
            hardware.hang(in: call)
            await expectEnd(within: 5) {
                await #expect(throws: (any Error).self) {
                    try await player.start(signature: first, mode: .overMusic)
                }
            }
            #expect(!hardware.hasSounded)
            try await expectNothingLeftOnceItGoesOn()
        }

        /// The old loop is silent too: a start that throws leaves nothing playing.
        @Test func aStartInPlaceOfAnotherLoopEndsInTime() async throws {
            try await player.start(signature: first, mode: .overMusic)
            hardware.hang(in: .halt)
            await expectEnd(within: 5) {
                await #expect(throws: (any Error).self) {
                    try await player.start(signature: second, mode: .overMusic)
                }
            }
            hardware.forgetSounds()
            #expect(isSilent)
            try await expectNothingLeftOnceItGoesOn()
        }

        /// The wait for headphones and a slow iOS count together.
        @Test func aStartThatWaitsForHeadphonesEndsInTime() async throws {
            hardware.change(to: FakeAudioHardware.speaker)
            hardware.onceDuringActivation { Thread.sleep(forTimeInterval: 2.5) }
            await expectEnd(within: 5) {
                await #expect(throws: (any Error).self) {
                    try await player.start(signature: first, mode: .overMusic)
                }
            }
            hardware.change(to: FakeAudioHardware.earbuds)
            try await expectNothingLeftOnceItGoesOn()
        }

        @Test(arguments: [FakeAudioHardware.HangingCall.halt, .deactivate])
        func aStopEndsInTime(hangingIn call: FakeAudioHardware.HangingCall) async throws {
            try await player.start(signature: first, mode: .overMusic)
            hardware.hang(in: call)
            await expectEnd(within: 1) { await player.stop() }
            hardware.forgetSounds()
            #expect(isSilent)
            #expect(await !player.isPlaying)
            try await expectNothingLeftOnceItGoesOn()
        }

        /// Neither waits for the other, and nothing plays afterwards.
        @Test(arguments: [FakeAudioHardware.HangingCall.activate, .play])
        func aStopDuringAStartThatHangs(in call: FakeAudioHardware.HangingCall) async throws {
            hardware.hang(in: call)
            let begun = starting(first)
            try await wait { hardware.calls.contains(call == .play ? .play : .activate(.study)) }
            await expectEnd(within: 1) { await player.stop() }
            #expect(await !begun.value)
            #expect(!hardware.hasSounded)
            try await expectNothingLeftOnceItGoesOn()
        }

        /// The stop has given up waiting, and its clean-up comes only when the next loop is called for.
        @Test(arguments: [FakeAudioHardware.HangingCall.halt, .deactivate])
        func aStopLeavesTheNextLoopAlone(hangingIn call: FakeAudioHardware.HangingCall) async throws
        {
            try await player.start(signature: first, mode: .overMusic)
            hardware.hang(in: call)
            await player.stop()
            let next = starting(second)
            try await Task.sleep(for: .milliseconds(200))
            hardware.goOn()
            #expect(await next.value)
            try await Task.sleep(for: .milliseconds(500))
            #expect(hardware.heard().map(\.signature) == [second])
            #expect(await player.isPlaying)
        }

        @Test(arguments: [FakeAudioHardware.HangingCall.activate, .play])
        func anOvertakenStartNeverPlays(hangingIn call: FakeAudioHardware.HangingCall) async throws
        {
            hardware.hang(in: call)
            let old = starting(first)
            try await wait { hardware.calls.contains(call == .play ? .play : .activate(.study)) }
            let new = starting(second)
            try await Task.sleep(for: .milliseconds(200))
            #expect(!hardware.hasSounded)
            hardware.goOn()
            #expect(await new.value)
            #expect(await !old.value)
            // Not for a moment either.
            #expect(hardware.enginesHeard == [hardware.engine])
            for _ in 0..<4 {
                #expect(hardware.heard().map(\.signature) == [second])
                try await Task.sleep(for: .milliseconds(200))
            }
        }

        /// The first start is heard already, but isn't done. If the new one fails, the old one doesn't come back.
        @Test(arguments: [false, true])
        func anOvertakenStartThatIsHeardFallsSilent(newOneFails: Bool) async throws {
            hardware.whilePlayRuns { [hardware] in
                // The next look opens the gate.
                hardware.hang(in: .outputs, after: 1, once: !newOneFails)
            }
            let old = starting(first)
            try await wait { hardware.isHanging && hardware.hasSounded }
            hardware.whilePlayRuns(nil)
            // Not `starting`, which waits until the new start has stopped looking for the outputs, up to 1 s.
            let called = ContinuousClock.now
            let new = OwnThread.begin { [player, second] in
                (try? await player.start(signature: second, mode: .overMusic)) != nil
            }
            #expect(try await silence(after: called) < .milliseconds(800))
            hardware.forgetSounds()
            #expect(isSilent)
            if newOneFails {
                #expect(await !new.value)
                #expect(await !old.value)
                try await expectNothingLeftOnceItGoesOn()
            } else {
                hardware.goOn()
                #expect(await new.value)
                #expect(await !old.value)
                #expect(hardware.heard().map(\.signature) == [second])
            }
        }

        /// Earbuds drop, and iOS is too busy to say where the sound goes now: it may be the speaker. The times are
        /// longer than those of the player, for a busy Mac.
        @Test(arguments: [
            (AudioNotice.outputIsGone, Duration.milliseconds(150)),
            (.outputsMayHaveChanged, .milliseconds(500)),
        ])
        func aLoopFallsSilentIfItsOutputsStayUnknown(
            notice: AudioNotice, limit: Duration
        ) async throws {
            try await player.start(signature: first, mode: .overMusic)
            hardware.hang(in: .outputs)
            hardware.changeWithoutNotice(to: FakeAudioHardware.speaker)
            let told = ContinuousClock.now
            let telling = OwnThread.begin { [hardware] in hardware.send(notice) }
            #expect(try await silence(after: told) < limit)
            hardware.forgetSounds()
            #expect(isSilent)
            #expect(await !player.isPlaying)
            hardware.goOn()
            await telling.value
            // The same headphones never bring it back.
            hardware.change(to: FakeAudioHardware.earbuds)
            try await Task.sleep(for: .milliseconds(1_500))
            #expect(await !player.isPlaying)
            try await expectNothingLeftOnceItGoesOn()
        }

        /// The look that lets the sound out has read "earbuds" and comes back late. Meanwhile they have dropped, and
        /// iOS didn't say in time where the sound goes. The old answer must not count any more.
        @Test(arguments: [AudioNotice.outputIsGone, .outputsMayHaveChanged])
        func anAnswerFromBeforeTheNoticeLetsNothingOut(notice: AudioNotice) async throws {
            hardware.whilePlayRuns { [hardware] in hardware.holdNextAnswer() }
            let start = starting(first)
            try await wait { hardware.isHoldingAnswer }
            hardware.whilePlayRuns(nil)
            hardware.hang(in: .outputs)
            hardware.changeWithoutNotice(to: FakeAudioHardware.speaker)
            await OwnThread.begin { [hardware] in hardware.send(notice) }.value
            hardware.releaseAnswer()
            #expect(await !start.value)
            #expect(!hardware.hasSounded)
            hardware.changeWithoutNotice(to: FakeAudioHardware.earbuds)
            try await expectNothingLeftOnceItGoesOn()
        }

        /// The same, but the old answer comes while iOS still has time to answer the notice.
        @Test func anOlderAnswerLetsNothingOutWhileANoticeWaits() async throws {
            hardware.whilePlayRuns { [hardware] in hardware.holdNextAnswer() }
            let start = starting(first)
            try await wait { hardware.isHoldingAnswer }
            hardware.whilePlayRuns(nil)
            hardware.hang(in: .outputs)
            hardware.changeWithoutNotice(to: FakeAudioHardware.speaker)
            let telling = OwnThread.begin { [hardware] in hardware.send(.outputsMayHaveChanged) }
            try await wait { hardware.isHanging }
            hardware.releaseAnswer()
            #expect(await !start.value)
            await telling.value
            #expect(!hardware.hasSounded)
            hardware.changeWithoutNotice(to: FakeAudioHardware.earbuds)
            try await expectNothingLeftOnceItGoesOn()
        }

        /// The harmless side of the same rule: the notice is answered soon, and nothing has changed. The start goes
        /// on with a newer look.
        @Test func aNoticeWithoutAChangeDuringTheLastLookEndsNoStart() async throws {
            hardware.whilePlayRuns { [hardware] in hardware.holdNextAnswer() }
            let start = starting(first)
            try await wait { hardware.isHoldingAnswer }
            hardware.whilePlayRuns(nil)
            // Only the look of the notice hangs.
            hardware.hang(in: .outputs, once: true)
            let telling = OwnThread.begin { [hardware] in hardware.send(.outputsMayHaveChanged) }
            try await wait { hardware.isHanging }
            hardware.releaseAnswer()
            try await Task.sleep(for: .milliseconds(50))
            hardware.goOn()
            await telling.value
            #expect(await start.value)
            #expect(hardware.heard().map(\.signature) == [first])
            #expect(await player.isPlaying)
        }

        enum NextLook: CaseIterable { case sameEarbuds, otherEarbuds, speaker, noAnswer }

        /// A new subject while a loop plays. During the first look of the new start iOS says that an output is
        /// gone, but not in time where the sound goes. The old loop ends, and the answer from before counts for
        /// nothing. So the start looks again: it plays only if the same earbuds are still there.
        @Test(arguments: NextLook.allCases)
        func aStartLooksAgainAfterANoticeWithoutAnAnswer(finds next: NextLook) async throws {
            try await player.start(signature: first, mode: .overMusic)
            hardware.holdNextAnswer()
            // Not `starting`, which would wait for the look.
            let start = OwnThread.begin { [player, second] in
                (try? await player.start(signature: second, mode: .overMusic)) != nil
            }
            try await wait { hardware.isHoldingAnswer }
            hardware.hang(in: .outputs)
            await OwnThread.begin { [hardware] in hardware.send(.outputIsGone) }.value
            hardware.forgetSounds()
            hardware.releaseAnswer()
            #expect(isSilent)
            try await Task.sleep(for: .milliseconds(100))
            #expect(!hardware.hasSounded, "nobody has told the outputs since the notice")
            switch next {
            case .sameEarbuds, .noAnswer: break
            case .otherEarbuds: hardware.changeWithoutNotice(to: FakeAudioHardware.otherEarbuds)
            case .speaker: hardware.changeWithoutNotice(to: FakeAudioHardware.speaker)
            }
            if next != .noAnswer { hardware.goOn() }
            if next == .sameEarbuds {
                #expect(await start.value)
                #expect(hardware.heard().map(\.signature) == [second])
                #expect(await player.isPlaying)
            } else {
                await expectEnd(within: 5) { #expect(await !start.value) }
                #expect(!hardware.hasSounded)
                #expect(await !player.isPlaying)
                hardware.changeWithoutNotice(to: FakeAudioHardware.earbuds)
                try await expectNothingLeftOnceItGoesOn()
            }
        }

        /// iOS also reports changes that don't concern the loop, such as a new microphone.
        @Test(arguments: [AudioNotice.outputIsGone, .outputsMayHaveChanged])
        func aNoticeWithoutAChangeEndsNothing(notice: AudioNotice) async throws {
            try await player.start(signature: first, mode: .overMusic)
            let calls = hardware.calls
            // Only once for an output that is gone: each has to be answered within 40 ms, also on a busy Mac.
            for _ in 0..<(notice == .outputIsGone ? 1 : 20) { hardware.send(notice) }
            try await Task.sleep(for: .milliseconds(500))
            #expect(hardware.calls == calls)
            #expect(hardware.heard().map(\.signature) == [first])
            #expect(await player.isPlaying)
        }

        /// ws1's tracker asks all the time. If iOS doesn't answer, the questions must not pile up and take the
        /// threads that a stop needs.
        @Test func askingWhetherItPlaysHoldsUpNoStop() async throws {
            try await player.start(signature: first, mode: .overMusic)
            hardware.hang(in: .outputs)
            await expectEnd(within: 1) {
                let questions = (0..<100).map { _ in Task { [player] in await player.isPlaying } }
                for question in questions { #expect(await !question.value) }
            }
            await expectEnd(within: 1) { await player.stop() }
            hardware.forgetSounds()
            #expect(isSilent)
            try await expectNothingLeftOnceItGoesOn()
        }

        /// Docs can close while music plays in another app. iOS then starts Nightcue only for this stop.
        @Test func aStopWithoutALoopTouchesNothing() async throws {
            await player.stop()
            await player.stop()
            try await Task.sleep(for: .milliseconds(300))
            #expect(hardware.calls.isEmpty)
            #expect(!hardware.isActive)
            try await player.start(signature: first, mode: .overMusic)
            await player.stop()
            let calls = hardware.calls
            await player.stop()
            try await Task.sleep(for: .milliseconds(300))
            #expect(hardware.calls == calls)
        }
    }
}

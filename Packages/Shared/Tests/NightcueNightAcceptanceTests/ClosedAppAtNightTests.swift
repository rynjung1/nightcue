import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
import Testing

// Task 12d. iOS can end the app during a night, and an automation can start it again at 03:00. The new coordinator must
// not let the study loop play beside someone who sleeps.

private let sigA = SignatureID(rawValue: "sig-01")
private let hour: TimeInterval = 3_600

/// The app, started again at this time with what the last one left behind.
private func newApp(after old: DayBench, at time: Date) -> DayBench {
    let new = DayBench(time)
    let sleep = old.setting.withLock { $0.sleep }
    new.setting.withLock { $0.sleep = sleep }
    return new
}

extension DayBench {
    fileprivate var openNight: Date? { setting.withLock { $0.sleep?.openNight } }

    /// Tries the study sound as a session's start would, and leaves nothing playing.
    fileprivate func expectStudySound(_ isAllowed: Bool, _ when: Comment) async {
        do {
            try await coordinator.studySound.start(signature: sigA, mode: .alone)
            #expect(isAllowed, when)
            #expect(player.playing == sigA, when)
        } catch {
            #expect(!isAllowed, when)
            #expect(error as? NightCoordinatorError == .studySoundNotAllowed, when)
            #expect(player.playing == nil, when)
        }
        await coordinator.studySound.stop()
    }
}

@Suite(.timeLimit(.minutes(1))) struct ClosedAppAtNightTests {
    let evening: Date
    init() throws { evening = try at("2025-06-10T23:00") }

    @Test func theStudySoundStaysOffUntilTwelveHoursAfterTheStart() async throws {
        let old = DayBench(evening)
        try await old.startAfterACheck()
        #expect(old.openNight == evening)

        let new = newApp(after: old, at: evening + 4 * hour)
        await new.expectStudySound(false, "03:00")
        #expect(new.player.calls.allSatisfy { if case .start = $0 { false } else { true } })
        new.clock.advance(by: 8 * hour - 1)
        await new.expectStudySound(false, "a second before 11:00")
        new.clock.advance(by: 1)
        await new.expectStudySound(true, "11:00")
        await old.coordinator.endNight()
    }

    /// The latest start counts, not the first one of the sleep.
    @Test func aNightThatWasStartedAgainCountsFromItsOwnStart() async throws {
        let old = DayBench(evening)
        try await old.startAfterACheck()
        old.clock.advance(by: 5 * hour)
        try await old.startAfterACheck()
        #expect(old.openNight == evening + 5 * hour)
        #expect(old.setting.withLock { $0.sleep?.start } == evening)
        let new = newApp(after: old, at: evening + 13 * hour)
        await new.expectStudySound(false, "noon, eight hours after the second start")
        await old.coordinator.endNight()
    }

    @Test func afterTheEndTheStudySoundIsAllowed() async throws {
        let old = DayBench(evening)
        try await old.startAfterACheck()
        old.clock.advance(by: 7 * hour)
        await old.coordinator.endNight()
        #expect(old.openNight == nil)
        #expect(old.setting.withLock { $0.sleep?.start } == evening, "the sleep is remembered")
        await old.expectStudySound(true, "in the same app")
        await newApp(after: old, at: evening + 8 * hour).expectStudySound(true, "in a new one")
    }

    /// Also a night that the closed app never ended.
    @Test func endingOrLeavingInTheNewAppAllowsIt() async throws {
        for leaves in [false, true] {
            let old = DayBench(evening)
            try await old.startAfterACheck()
            let new = newApp(after: old, at: evening + 7 * hour)
            if leaves {
                try await new.coordinator.prepare()
                await new.expectStudySound(false, "Start Night is open")
                await new.coordinator.leave()
            } else {
                await new.coordinator.endNight()
            }
            await new.expectStudySound(true, "leaves: \(leaves)")
            #expect(new.openNight == nil, "leaves: \(leaves)")
            await old.coordinator.endNight()
        }
    }

    /// Whoever opens Nightcue is awake. A night that runs isn't touched by it.
    @Test func openingTheAppAllowsItUnlessANightRuns() async throws {
        let old = DayBench(evening)
        try await old.startAfterACheck()
        await old.coordinator.appWasOpened()
        await old.expectStudySound(false, "the night runs")
        #expect(await old.coordinator.isNightRunning)
        #expect(old.openNight == evening)

        let new = newApp(after: old, at: evening + 7 * hour)
        await new.expectStudySound(false, "not opened yet")
        await new.coordinator.appWasOpened()
        await new.expectStudySound(true, "opened")
        // Also if iOS closes the app once more that morning.
        #expect(new.openNight == nil)
        #expect(new.setting.withLock { $0.sleep?.start } == evening, "the sleep is remembered")
        await newApp(after: new, at: evening + 8 * hour).expectStudySound(true, "opened before")

        try await new.startAfterACheck()
        await new.expectStudySound(false, "the next night")
        await new.coordinator.endNight()
        await old.coordinator.endNight()
    }

    /// Nobody knows then whether a night was open.
    @Test func aMemoryThatCannotBeReadKeepsItOff() async throws {
        let bench = DayBench(evening)
        bench.setting.withLock { $0.memoryFails = true }
        await bench.expectStudySound(false, "unreadable")
        bench.setting.withLock { $0.memoryFails = false }
        await bench.expectStudySound(true, "readable again")
        bench.setting.withLock { $0.memoryFails = true }

        let other = DayBench(evening)
        other.setting.withLock { $0.memoryFails = true }
        await other.coordinator.appWasOpened()
        await other.expectStudySound(true, "opened")
    }

    @Test func withoutAnOpenNightItIsAllowed() async throws {
        await DayBench(evening).expectStudySound(true, "nothing is remembered")
        let bench = DayBench(evening)
        bench.setting.withLock {
            $0.sleep = SleepStart(night: evening - 19 * hour, start: evening - 2 * hour)
        }
        await bench.expectStudySound(true, "a sleep that has ended")
    }

    /// The clock was set back since: how long ago the start was, nobody knows.
    @Test func aStartInTheFutureKeepsItOff() async throws {
        let old = DayBench(evening)
        try await old.startAfterACheck()
        await newApp(after: old, at: evening - 20 * hour).expectStudySound(false, "set back")
        await old.coordinator.endNight()
    }

    /// The end can't be written. In this app Ryan has ended the night; a new one is careful.
    @Test func anEndThatCannotBeRememberedStaysCareful() async throws {
        let old = DayBench(evening)
        try await old.startAfterACheck()
        old.setting.withLock { $0.memoryFails = true }
        await old.coordinator.endNight()
        await old.expectStudySound(true, "in the same app")
        await newApp(after: old, at: evening + hour).expectStudySound(false, "in a new one")
    }

    /// Everything is being deleted: nothing may be written after that.
    @Test func closingWritesNothing() async throws {
        let bench = DayBench(evening)
        try await bench.startAfterACheck()
        bench.setting.withLock { $0.sleep = nil }
        await bench.coordinator.close()
        await bench.coordinator.endNight()
        await bench.coordinator.leave()
        #expect(bench.setting.withLock { $0.sleep } == nil)
        await bench.coordinator.appWasOpened()
        await bench.expectStudySound(false, "closed for good")
    }

    @Test func theFileKeepsTheOpenNight() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "nightcue-\(UUID())")
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "sleep.json")
        let open = SleepStart(night: evening, start: evening, openNight: evening + 1.0 / 3)
        try await SleepMemory(file: file).save(open)
        #expect(try await SleepMemory(file: file).load() == open)
        // As written before there was an open night.
        let text = #"{"night":771000000,"start":771003600}"#
        try Data(text.utf8).write(to: file)
        #expect(try await SleepMemory(file: file).load()?.openNight == nil)
        #expect(try await SleepMemory(file: file).load() != nil)
    }
}

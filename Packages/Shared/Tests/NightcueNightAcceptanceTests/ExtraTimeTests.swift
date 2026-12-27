import Foundation
import NightcueCore
import NightcueNight
import NightcueTestSupport
import Synchronization
import Testing

// Task 12a. iOS may stop the app once the sound is off, so a night's end asks for time before that.

/// What was true when time was asked for, and when it was given back.
private final class Time: Sendable {
    struct Moment: Equatable, Sendable {
        var isNoiseOn: Bool
        var savedEnds: Int
    }
    private struct State: Sendable {
        var bench: DayBench?
        var asked: [Moment] = []
        var givenBack: [Moment] = []
    }
    private let state = Mutex(State())

    var asked: [Moment] { state.withLock { $0.asked } }
    var givenBack: [Moment] { state.withLock { $0.givenBack } }
    func watch(_ bench: DayBench) { state.withLock { $0.bench = bench } }
    func forget() { state.withLock { $0.bench = nil } }

    private var now: Moment {
        let bench = state.withLock { $0.bench }
        return Moment(
            isNoiseOn: bench?.engine.isNoisePlaying ?? false,
            savedEnds: bench?.saved.count { $0.stops == [.userEnded] } ?? 0)
    }

    func ask() -> @Sendable () -> Void {
        let moment = now
        state.withLock { $0.asked.append(moment) }
        return {
            let moment = self.now
            self.state.withLock { $0.givenBack.append(moment) }
        }
    }
}

extension DayBench {
    /// A night that has given a good estimate, so its end counts as the user's.
    fileprivate static func night(_ time: Time, _ waits: Waits, holdSave: Hold? = nil)
        async throws -> DayBench
    {
        let bench = try DayBench(waits, holdSave: holdSave, extraTime: { time.ask() })
        time.watch(bench)
        try await bench.startAfterACheck()
        try await bench.waitUntilSaved { _ in true }
        try await bench.sleep()
        try await waits.until { $0.asked.count == 1 }
        return bench
    }
}

private let before = Time.Moment(isNoiseOn: true, savedEnds: 0)
private let after = Time.Moment(isNoiseOn: false, savedEnds: 1)

@Test(.timeLimit(.minutes(1))) func anEndAsksForTimeWhileTheSoundIsOn() async throws {
    let time = Time()
    defer { time.forget() }
    let bench = try await DayBench.night(time, Waits())
    #expect(time.asked.isEmpty)
    await bench.coordinator.endNight()
    #expect(time.asked == [before])
    #expect(time.givenBack == [after], "given back once, after the end is saved")
}

@Test(.timeLimit(.minutes(1))) func theLastEndAsksForTimeToo() async throws {
    let time = Time()
    defer { time.forget() }
    let waits = Waits()
    let bench = try await DayBench.night(time, waits)
    waits.end(0)
    while time.givenBack.isEmpty {
        try Task.checkCancellation()
        await Task.yield()
    }
    #expect(time.asked == [before])
    #expect(time.givenBack == [after])
    #expect(await !bench.coordinator.isNightRunning)
}

/// The sound doesn't wait for a slow store, and the time is needed until the store has answered.
@Test(.timeLimit(.minutes(1)), arguments: ["by the user", "after 12 hours"])
func theTimeLastsUntilTheStoreAnswers(_ end: String) async throws {
    let time = Time()
    defer { time.forget() }
    let hold = Hold(isArmed: false)
    let waits = Waits()
    let bench = try await DayBench.night(time, waits, holdSave: hold)
    await hold.arm()
    let ending = Task {
        if end == "by the user" { await bench.coordinator.endNight() } else { waits.end(0) }
    }
    await hold.untilSomeoneWaits()
    while bench.engine.isNoisePlaying {
        try Task.checkCancellation()
        await Task.yield()
    }
    try await Task.sleep(for: .milliseconds(50))
    #expect(time.asked.count == 1 && time.givenBack.isEmpty)
    await hold.open()
    await ending.value
    while time.givenBack.isEmpty {
        try Task.checkCancellation()
        await Task.yield()
    }
    #expect(time.givenBack == [after])
}

/// The retry comes a minute later, and iOS gives less than that.
@Test(.timeLimit(.minutes(1))) func aFullPhoneGivesTheTimeBack() async throws {
    let time = Time()
    defer { time.forget() }
    let waits = Waits()
    let bench = try await DayBench.night(time, waits)
    bench.setting.withLock { $0.saveFailures = 1 }
    await bench.coordinator.endNight()
    #expect(time.givenBack == [Time.Moment(isNoiseOn: false, savedEnds: 0)])
    try await waits.until { $0.asked.count == 2 }
    waits.end(1)
    try await bench.waitUntilSaved { $0.stops == [.userEnded] }
    #expect(time.asked.count == 1 && time.givenBack.count == 1)
}

@Test(.timeLimit(.minutes(1))) func withoutANightNoTimeIsNeeded() async throws {
    let time = Time()
    defer { time.forget() }
    let bench = try DayBench(Waits(), extraTime: { time.ask() })
    time.watch(bench)
    await bench.coordinator.endNight()
    try await bench.coordinator.prepare()
    await bench.coordinator.leave()
    await bench.coordinator.endNight()
    #expect(time.asked.isEmpty && time.givenBack.isEmpty)
}

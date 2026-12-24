import AVFoundation
import NightcueAudio
import NightcueCore
import Synchronization
import Testing

@testable import S4StudyAudio

/// A player that does as the test says.
private final class PretendPlayer: StudySoundPlayer {
    struct State {
        var isPlaying = false
        var starts: [(sound: SignatureID, mode: ListeningMode)] = []
        var stops = 0
        /// What the next start throws.
        var failure: (any Error)?
        var duringStart: (@Sendable () async -> Void)?
    }
    let state = Mutex(State())

    func start(signature: SignatureID, mode: ListeningMode) async throws {
        let during = state.withLock { state in
            state.starts.append((signature, mode))
            return state.duringStart
        }
        await during?()
        try state.withLock { state in
            defer { state.failure = nil }
            if let failure = state.failure { throw failure }
            state.isPlaying = true
        }
    }
    func stop() async {
        state.withLock {
            $0.stops += 1
            $0.isPlaying = false
        }
    }
    var isPlaying: Bool { get async { state.withLock { $0.isPlaying } } }
    var starts: Int { state.withLock { $0.starts.count } }
}

/// Time passes only when the test says so.
private final class PretendClock: Sendable {
    private let time = Mutex(1_000.0)
    var now: Double { time.withLock { $0 } }
    func pass(_ seconds: Double) { time.withLock { $0 += seconds } }
    /// Ends early if its task is cancelled, like a real one.
    func sleep(_ seconds: Double) async throws {
        let end = now + seconds
        while now < end { try await Task.sleep(for: .milliseconds(2)) }
    }
}

@MainActor private final class Rows {
    var all: [String] = []
}

@MainActor struct ProbeTests {
    private let player = PretendPlayer()
    private let clock = PretendClock()
    private let rows = Rows()
    private let probe: Probe
    private let sound = SignatureID(rawValue: "sig-03")

    init() {
        probe = Probe(
            player: player, now: { [clock] in clock.now },
            sleep: { [clock] in try await clock.sleep($0) }, grants: { ", buffer 10 ms" },
            record: { [rows] in rows.all.append("\($0) \($1)") })
        rows.all = []
    }

    private func wait(until isTrue: () -> Bool) async throws {
        for _ in 0..<1_000 where !isTrue() { try await Task.sleep(for: .milliseconds(5)) }
        #expect(isTrue())
    }

    @Test func aStartIsPassedOnAndRecorded() async throws {
        clock.pass(5)
        player.state.withLock { $0.duringStart = { [clock] in clock.pass(0.5) } }
        try await probe.start(sound, .alone, from: "a test")
        let starts = player.state.withLock { $0.starts }
        #expect(starts.count == 1 && starts.first?.sound == sound && starts.first?.mode == .alone)
        #expect(
            rows.all == [
                "0.0 start called: sig-03, alone, from a test, Debug build",
                "0.5 start returned after 0.50 s",
            ])
        #expect(probe.error == nil)
    }

    @Test func aStartThatThrowsIsShownAndRecorded() async throws {
        struct NoHeadphones: Error {}
        player.state.withLock {
            $0.failure = NoHeadphones()
            $0.duringStart = { [clock] in clock.pass(3) }
        }
        await #expect(throws: NoHeadphones.self) {
            try await probe.start(sound, .overMusic, from: "a test")
        }
        #expect(rows.all.last == "3.0 start threw after 3.00 s: NoHeadphones()")
        #expect(probe.error == "NoHeadphones()")
        // The next start clears it.
        try await probe.start(sound, .overMusic, from: "a test")
        #expect(probe.error == nil)
    }

    /// It names nothing else, whatever iOS put into it.
    @Test func anErrorOfIOSIsItsDomainAndCode() {
        let error = NSError(domain: "audio", code: 7, userInfo: [NSLocalizedDescriptionKey: "name"])
        #expect(Probe.text(for: error) == "audio 7")
    }

    @Test func aStopIsPassedOnAndRecorded() async throws {
        try await probe.start(sound, .overMusic, from: "a test")
        clock.pass(2)
        rows.all = []
        await probe.stop()
        #expect(player.state.withLock { $0.stops } == 1)
        #expect(rows.all == ["2.0 stop called", "2.0 stop returned after 0.00 s"])
    }

    /// Only changes get a row, and the buffer is read when it begins to play.
    @Test func everyChangeOfIsPlayingIsRecorded() async throws {
        await probe.look()
        #expect(rows.all.isEmpty && !probe.isPlaying)
        try await probe.start(sound, .overMusic, from: "a test")
        rows.all = []
        for _ in 0..<3 {
            clock.pass(0.25)
            await probe.look()
        }
        #expect(rows.all == ["0.25 isPlaying true, buffer 10 ms"])
        #expect(probe.isPlaying)
        // The loop was lost by itself.
        player.state.withLock { $0.isPlaying = false }
        clock.pass(0.25)
        await probe.look()
        #expect(rows.all.last == "1.0 isPlaying false")
        #expect(!probe.isPlaying)
    }

    @Test func onceAMinuteItSaysThatItRuns() async throws {
        // From the start of the run, not of the app.
        clock.pass(30)
        try await probe.start(sound, .overMusic, from: "a test")
        await probe.look()
        rows.all = []
        for _ in 0..<485 {
            clock.pass(0.25)
            await probe.look()
        }
        #expect(
            rows.all == [
                "60.0 still running, isPlaying true", "120.0 still running, isPlaying true",
            ])
    }

    /// A suspended app can't look. That must not pass for a time without changes.
    @Test func aGapBetweenTheLooksIsRecorded() async {
        await probe.look()
        clock.pass(43)
        await probe.look()
        #expect(rows.all == ["43.0 no look for 43.00 s: the app slept or was held up"])
    }

    // MARK: In 15 s

    @Test func aStartIn15SecondsComesThenAndNotBefore() async throws {
        probe.startLater(sound, .alone, from: "a test")
        #expect(probe.isCountingDown)
        clock.pass(14.9)
        try await Task.sleep(for: .milliseconds(100))
        #expect(player.starts == 0)
        clock.pass(0.1)
        try await wait { rows.all.count == 3 }
        #expect(player.starts == 1)
        #expect(!probe.isCountingDown)
        #expect(rows.all.first == "0.0 start in 15 s asked for")
        #expect(rows.all.contains { $0.contains("start called: sig-03, alone") })
    }

    /// Without a pretend sleep, as in the app. All but 50 ms has passed before the countdown begins.
    @Test func theRealSleepEndsToo() async throws {
        let probe = Probe(player: player, now: { [clock] in clock.now }, record: { _, _ in })
        probe.startLater(sound, .alone, from: "a test")
        clock.pass(14.95)
        #expect(player.starts == 0)
        try await wait { player.starts == 1 }
    }

    enum Drop: CaseIterable { case stop, start, another }

    /// Whatever is asked for later takes its place.
    @Test(arguments: Drop.allCases) func aStartIn15SecondsCanBeDropped(by drop: Drop) async throws {
        probe.startLater(sound, .alone, from: "a test")
        clock.pass(5)
        switch drop {
        case .stop: await probe.stop()
        case .start: try await probe.start(sound, .overMusic, from: "a test")
        case .another: probe.startLater(sound, .overMusic, from: "a test")
        }
        #expect(rows.all.contains("5.0 the start in 15 s is dropped"))
        #expect(probe.isCountingDown == (drop == .another))
        clock.pass(10)
        try await Task.sleep(for: .milliseconds(100))
        #expect(player.starts == (drop == .start ? 1 : 0), "the first one never comes")
        if drop == .another {
            clock.pass(5)
            try await wait { player.starts == 1 }
            #expect(player.state.withLock { $0.starts.first?.mode } == .overMusic)
        }
    }

    /// The app was suspended, and wakes up when nobody expects a sound any more.
    @Test func aStartThatIsMuchTooLateIsDropped() async throws {
        probe.startLater(sound, .alone, from: "a test")
        clock.pass(600)
        try await wait { !probe.isCountingDown }
        #expect(rows.all.last == "600.0 the start in 15 s is dropped, because the app slept")
        #expect(player.starts == 0)
    }

    // MARK: Quiet by itself

    /// Neither making it, as at a launch, nor looking starts anything.
    @Test func withoutAButtonNothingStarts() async {
        for _ in 0..<500 {
            clock.pass(0.25)
            await probe.look()
        }
        #expect(player.starts == 0)
    }

    @Test func theAppUsesThePlayerOfTheModule() {
        #expect(S4.player as AnyObject === AudioServices.shared.studySound as AnyObject)
        #expect(Set(S4.sounds).count == 9)
    }

    /// With the time of the notice, not of its row.
    @Test func aNoticeIsRecordedFromAnyThread() async throws {
        clock.pass(1)
        probe.note("NOTICE a")
        // Its row is only written once the main thread is free.
        clock.pass(1)
        #expect(rows.all.isEmpty)
        try await wait { rows.all == ["1.0 NOTICE a"] }
        await Task.detached { [probe] in probe.note("NOTICE b") }.value
        try await wait { rows.all == ["1.0 NOTICE a", "2.0 NOTICE b"] }
    }
}

struct PhoneNoticesTests {
    /// Never an id, only whether it was there before.
    @Test func outputsAreSameOrOther() {
        let memory = OutputMemory()
        let first = OutputMemory.Output(type: "BluetoothA2DPOutput", id: "hidden-1")
        let speaker = OutputMemory.Output(type: "Speaker", id: "hidden-2")
        memory.remember([first])
        #expect(memory.describe([speaker]) == "Speaker (other)")
        #expect(memory.describe([]) == "no output")
        #expect(memory.describe([first]) == "BluetoothA2DPOutput (same)")
        // The same ones with another type, and new ones.
        #expect(
            memory.describe([.init(type: "BluetoothLE", id: "hidden-1")]) == "BluetoothLE (same)")
        #expect(
            memory.describe([.init(type: "BluetoothA2DPOutput", id: "hidden-3")])
                == "BluetoothA2DPOutput (other)")
    }

    @Test func noticesHaveTheirReason() {
        func text(_ name: Notification.Name, _ info: [String: UInt]) -> String {
            PhoneNotices.text(for: Notification(name: name, userInfo: info), OutputMemory())
        }
        let gone = AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue
        let route = text(
            AVAudioSession.routeChangeNotification, [AVAudioSessionRouteChangeReasonKey: gone])
        #expect(route.hasPrefix("NOTICE route, old device gone, no output to "))
        let type = AVAudioSessionInterruptionTypeKey
        let interruption = AVAudioSession.interruptionNotification
        #expect(
            text(interruption, [type: AVAudioSession.InterruptionType.began.rawValue])
                == "NOTICE interruption began, reason none")
        #expect(
            text(interruption, [type: AVAudioSession.InterruptionType.ended.rawValue])
                == "NOTICE interruption ended, should not resume")
        #expect(text(.AVAudioEngineConfigurationChange, [:]).contains("engine configuration"))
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

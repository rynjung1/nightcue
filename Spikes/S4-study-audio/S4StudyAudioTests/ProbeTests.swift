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
            outputs: { "Headphones (output 1)" },
            record: { [rows] in rows.all.append("\($0) \($1)") })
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
                "0.0 start called: sig-03, alone, from a test, Debug build, Headphones (output 1)",
                "0.5 start returned after 0.50 s, Headphones (output 1)",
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
        #expect(
            rows.all.last == "3.0 start threw after 3.00 s: NoHeadphones(), Headphones (output 1)")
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
        #expect(rows.all == ["0.25 isPlaying true, Headphones (output 1), buffer 10 ms"])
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
                "60.0 still running, isPlaying true, buffer 10 ms",
                "120.0 still running, isPlaying true, buffer 10 ms",
            ])
    }

    /// A suspended app can't look. That must not pass for a time without changes.
    @Test func aGapBetweenTheLooksIsRecorded() async {
        await probe.look()
        clock.pass(43)
        await probe.look()
        #expect(rows.all == ["43.0 no look for 43.00 s: the app slept or was held up"])
    }

    /// Not at `init`, where iOS doesn't say yet whether the phone is locked.
    @Test func theLaunchIsRecordedWhenItIsOver() {
        #expect(rows.all.isEmpty)
        clock.pass(0.5)
        probe.hasLaunched()
        #expect(rows.all == ["0.5 the app was launched, Debug build"])
    }

    @Test func theBufferIsRecordedOnce10SecondsAfterALock() async throws {
        clock.pass(1)
        probe.noteLock()
        try await wait { rows.all == ["1.0 iPhone locked"] }
        rows.all = []
        for _ in 0..<100 {
            clock.pass(0.25)
            await probe.look()
        }
        #expect(rows.all == ["11.0 10 s after the lock, isPlaying false, buffer 10 ms"])
    }

    // MARK: 10 minutes

    /// Looks four times a second for so long.
    private func look(for seconds: Double) async {
        for _ in 0..<Int(seconds * 4) {
            clock.pass(0.25)
            await probe.look()
        }
    }
    private var stops: Int { player.state.withLock { $0.stops } }

    @Test func itStopsByItselfAfter10Minutes() async throws {
        clock.pass(300)
        try await probe.start(sound, .overMusic, from: "a test")
        await look(for: 599.75)
        #expect(stops == 0 && probe.isPlaying)
        rows.all = []
        await look(for: 60)
        #expect(stops == 1 && !probe.isPlaying)
        #expect(rows.all.contains("600.0 10 minutes are over: S4 stops by itself"))
        #expect(rows.all.contains("600.0 stop called"))
        #expect(rows.all.filter { $0.contains("minutes are over") }.count == 1)
    }

    /// Each start has its own 10 minutes.
    @Test func aNewStartBeginsThe10MinutesAgain() async throws {
        try await probe.start(sound, .overMusic, from: "a test")
        await look(for: 500)
        try await probe.start(sound, .alone, from: "a test")
        await look(for: 599.75)
        #expect(stops == 0)
        await look(for: 0.25)
        #expect(stops == 1)
    }

    /// For example if a stop at nearly the same moment got to the player before the start.
    @Test func aSoundThatPlaysAfterAStopEndsToo() async throws {
        try await probe.start(sound, .overMusic, from: "a test")
        await probe.stop()
        player.state.withLock { $0.isPlaying = true }
        await look(for: 600)
        #expect(stops == 2)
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
    /// Never an id.
    @Test func outputsHaveNumbers() {
        let memory = OutputMemory()
        let first = OutputMemory.Output(type: "BluetoothA2DPOutput", id: "hidden-1")
        let speaker = OutputMemory.Output(type: "Speaker", id: "hidden-2")
        let other = OutputMemory.Output(type: "BluetoothA2DPOutput", id: "hidden-3")
        #expect(memory.describe([]) == "no output")
        #expect(memory.describe([first]) == "BluetoothA2DPOutput (output 1)")
        #expect(memory.describe([speaker]) == "Speaker (output 2)")
        #expect(
            memory.describe([other, first])
                == "BluetoothA2DPOutput (output 3)+BluetoothA2DPOutput (output 1)")
        // The same one with another type.
        #expect(
            memory.describe([.init(type: "BluetoothLE", id: "hidden-1")])
                == "BluetoothLE (output 1)")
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

    // MARK: How long after an output notice

    /// On a center of its own, where iOS sends nothing. `player` stands for what `PhoneAudio` does in between.
    private func observe(
        marksMoments: Bool = true, limit: Double = 1, player: @escaping @Sendable (UInt) -> Void,
        read: @escaping @Sendable () -> [OutputMemory.Output] = { [] }
    ) -> (center: NotificationCenter, rows: Rows) {
        let (center, rows) = (NotificationCenter(), Rows())
        let moments = NoticeMoments(marksMoments ? center : NotificationCenter())
        _ = center.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: nil, queue: nil
        ) {
            player($0.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0)
        }
        PhoneNotices.observe(
            OutputMemory(), moments, center: center, limit: limit, read: read
        ) { rows.add($0) }
        return (center, rows)
    }

    private final class Rows: Sendable {
        private let all = Mutex<[String]>([])
        func add(_ row: String) { all.withLock { $0.append(row) } }
        var now: [String] { all.withLock { $0 } }
    }

    private static let gone = AVAudioSession.RouteChangeReason.oldDeviceUnavailable
    private static let new = AVAudioSession.RouteChangeReason.newDeviceAvailable

    private static func post(
        _ reason: AVAudioSession.RouteChangeReason, to center: NotificationCenter
    ) {
        center.post(
            name: AVAudioSession.routeChangeNotification, object: nil,
            userInfo: [AVAudioSessionRouteChangeReasonKey: reason.rawValue])
    }

    /// The number before `text`.
    private func milliseconds(_ row: String, _ text: String) throws -> Double {
        let end = try #require(row.range(of: " ms\(text)")).lowerBound
        return try #require(Double(row[..<end].split(separator: " ").last ?? ""))
    }

    @Test func aRowHasTheShareOfThePlayerAndTheReading() throws {
        let reads = Mutex(0)
        let (center, rows) = observe(
            player: { _ in Thread.sleep(forTimeInterval: 0.1) },
            read: {
                reads.withLock { $0 += 1 }
                Thread.sleep(forTimeInterval: 0.05)
                return [.init(type: "PretendOutput", id: "hidden-1")]
            })
        Self.post(Self.gone, to: center)
        center.post(name: .AVAudioEngineConfigurationChange, object: nil)
        #expect(rows.now.count == 2)
        let row = try #require(rows.now.first)
        // The outputs of just that reading, and no other. The numbers begin with those that iOS has now.
        #expect(row.hasPrefix("NOTICE route, old device gone, no output to PretendOutput (output "))
        #expect(!row.contains("hidden-1"))
        #expect(reads.withLock { $0 } == 1)
        #expect(try (100..<1_000).contains(milliseconds(row, " after the notice")))
        #expect(row.contains(", outputs read elsewhere in ") && row.hasSuffix(" ms"))
        #expect(try (50..<1_000).contains(milliseconds(row + " end", " end")))
        #expect(rows.now.last == "NOTICE engine configuration changed")
    }

    enum Second: CaseIterable { case insideTheFirst, doneBeforeTheFirst, outlastsTheFirst }

    /// The second comes 0.3 s after the first, which the player still handles then.
    @Test(arguments: Second.allCases) func twoNoticesKeepTheirTimes(second: Second) async throws {
        let isDue = DispatchSemaphore(value: 0)
        let inner = Mutex<(@Sendable () -> Void)?>(nil)
        let (center, rows) = observe(player: { reason in
            guard reason == Self.gone.rawValue else {
                if second == .outlastsTheFirst { Thread.sleep(forTimeInterval: 0.6) }
                return
            }
            Thread.sleep(forTimeInterval: 0.3)
            isDue.signal()
            inner.withLock { $0 }?()
            Thread.sleep(forTimeInterval: 0.3)
        })
        if second == .insideTheFirst {
            inner.withLock { $0 = { Self.post(Self.new, to: center) } }
            Self.post(Self.gone, to: center)
        } else {
            await withTaskGroup { group in
                group.addTask { await Self.onAThread { Self.post(Self.gone, to: center) } }
                group.addTask {
                    await Self.onAThread {
                        isDue.wait()
                        Self.post(Self.new, to: center)
                    }
                }
            }
        }
        #expect(rows.now.count == 2)
        let last = try #require(rows.now.last)
        #expect(last.contains("new device") == (second == .outlastsTheFirst))
        let newRow = try #require(rows.now.first { $0.contains("new device") })
        let goneRow = try #require(rows.now.first { $0.contains("old device gone") })
        // With the time of the other one it would be 0.3 s more or less.
        let newTime = try milliseconds(newRow, " after the notice")
        #expect(second == .outlastsTheFirst ? (600..<800).contains(newTime) : newTime < 200)
        #expect(try milliseconds(goneRow, " after the notice") >= 600)
    }

    private static func onAThread(_ body: @escaping @Sendable () -> Void) async {
        await withCheckedContinuation { done in
            DispatchQueue.global().async {
                body()
                done.resume()
            }
        }
    }

    @Test func aMissingMomentIsSaid() throws {
        let (center, rows) = observe(marksMoments: false, player: { _ in })
        Self.post(Self.gone, to: center)
        let row = try #require(rows.now.first)
        #expect(row.contains(", moment of the notice missing, outputs read elsewhere in "))
    }

    /// As if iOS held a lock until the notice returns.
    @Test func aReadingThatHangsHasItsRowMeanwhile() throws {
        let lock = NSLock()
        let isRead = DispatchSemaphore(value: 0)
        let (center, rows) = observe(limit: 0.1, player: { _ in }) {
            lock.withLock {}
            isRead.signal()
            return []
        }
        lock.lock()
        Self.post(Self.gone, to: center)
        let row = rows.now.first
        #expect(isRead.wait(timeout: .now()) == .timedOut, "it still hangs")
        lock.unlock()
        #expect(isRead.wait(timeout: .now() + 5) == .success)
        #expect(rows.now.count == 1)
        let text = try #require(row)
        // The reason and the two times. Outputs could only come from another question to iOS.
        #expect(text.hasPrefix("NOTICE route, old device gone, "))
        #expect(text.split(separator: ", ").count == 4)
        #expect(!text.contains(" to ") && !text.contains("(output ") && !text.contains("no output"))
        #expect(try milliseconds(text, " after the notice") < 100)
        #expect(text.hasSuffix(", outputs not read elsewhere within 100 ms"))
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

    /// The screen shows a red line for `hasTrouble`.
    @Test func aFileThatCannotBeWrittenLeavesTheSoundAlone() async throws {
        // Its folder can't be made, because a file is in the way.
        let blocked = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try Data().write(to: blocked)
        defer { try? FileManager.default.removeItem(at: blocked) }
        let record = Record(file: blocked.appending(path: "record.txt"))
        let player = PretendPlayer()
        let probe = Probe(
            player: player, now: { 0 }, record: { record.add($0, $1, phone: "locked") })
        #expect(!record.hasTrouble)
        try await probe.start(SignatureID(rawValue: "sig-01"), .alone, from: "a test")
        await probe.look()
        #expect(record.hasTrouble)
        #expect(record.rows.count == 3, "still on the screen")
        #expect(probe.isPlaying && probe.error == nil)
        await probe.stop()
        #expect(player.state.withLock { $0.stops == 1 && !$0.isPlaying })
    }
}

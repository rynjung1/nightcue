import Foundation
import NightcueCore
import Observation

/// Passes the buttons on to the player of the module, and records what comes of it. It has one rule of its
/// own about when the sound may play: not for longer than `longestRun`.
@MainActor @Observable final class Probe {
    /// Time to lock the iPhone or to take a call, in seconds.
    static let delay = 15.0
    /// If the app wakes up later than this after that time, nobody expects the sound any more.
    static let longestDelay = 2.0
    /// A sound that somebody forgot must not play all night. In seconds from the press of the start.
    static let longestRun = 600.0
    static let lookInterval = 0.25
    static let signInterval = 60.0
    /// From here on a gap between two looks gets a row.
    static let longestGap = 2.0
    /// From the lock to the row with the buffer, which iOS may have made longer by then.
    static let lockDelay = 10.0

    #if DEBUG
    static let build = "Debug"
    #else
    static let build = "Release"
    #endif

    /// When a row came.
    enum Moment: CustomStringConvertible {
        /// Since the count began.
        case seconds(Double)
        /// Without a time: how long the sound rose until the tap would tell how loud it was.
        case duringCheck

        var description: String {
            switch self {
            case .seconds(let seconds): "\(seconds)"
            case .duringCheck: "during the check"
            }
        }
    }

    /// As last read.
    private(set) var isPlaying = false
    /// Why the last start threw.
    private(set) var error: String?
    /// Whether a start in 15 s is on its way.
    var isCountingDown: Bool { countdown != nil }

    /// Whether a hearing check rises.
    private(set) var isInCheck = false
    /// Ends a hearing check at once, also if the start is to come in 15 s: its time would tell when the tap came.
    var whenPressed: (() -> Void)?
    /// Ends the hearing check and the comparison, right before the study sound is called.
    var beforePlay: (() async -> Void)?
    /// Grows with every call of the player and every stop. Only the latest call goes on after `beforePlay`.
    private var calls = 0
    /// Whether the latest of them is a call of the player.
    private var isStartLatest = false
    /// The last press of a start. The 10 minutes count from here, whatever the rows count from.
    private var limitStart: Double

    private var countdown: Task<Void, Never>?
    private let player: any StudySoundPlayer
    /// In seconds. Goes on while the phone sleeps.
    private let now: @Sendable () -> Double
    /// Only for tests. Not with a default closure: with Swift 6.3.3 a call to an async one can crash.
    private let sleep: (@Sendable (Double) async throws -> Void)?
    /// The buffer and the sample rate that iOS granted.
    private let grants: () -> String
    /// The current outputs, without a name.
    private let outputs: () -> String
    private let record: (Moment, String) -> Void
    /// The app's launch, or the last press of a start.
    private var runStart: Double
    private var starts = 0
    private var lastLook: Double?
    private var lastSign: Double
    /// When the row that follows a lock is due.
    private var lockRowDue: Double?

    /// Starts and records nothing.
    init(
        player: any StudySoundPlayer, now: @escaping @Sendable () -> Double,
        sleep: (@Sendable (Double) async throws -> Void)? = nil,
        grants: @escaping () -> String = { "" },
        outputs: @escaping () -> String = { "no output" },
        record: @escaping (Moment, String) -> Void
    ) {
        self.player = player
        self.now = now
        self.sleep = sleep
        self.grants = grants
        self.outputs = outputs
        self.record = record
        let start = now()
        runStart = start
        limitStart = start
        lastSign = start
    }

    /// Only once the app has launched: before, iOS doesn't say yet whether the phone is locked.
    func hasLaunched() { add("the app was launched, \(Self.build) build") }

    // MARK: Buttons and actions

    func start(_ sound: SignatureID, _ mode: ListeningMode, from origin: String) async throws {
        whenPressed?()
        dropCountdown()
        beginRun()
        limitStart = now()
        try await play(sound, mode, from: origin)
    }

    func startLater(_ sound: SignatureID, _ mode: ListeningMode, from origin: String) {
        whenPressed?()
        dropCountdown()
        beginRun()
        limitStart = now()
        add("start in \(Int(Self.delay)) s asked for")
        let due = now() + Self.delay
        countdown = Task {
            let left = due - now()
            if let sleep {
                try? await sleep(left)
            } else {
                try? await Task.sleep(for: .seconds(left))
            }
            guard !Task.isCancelled else { return }
            countdown = nil
            guard now() - due <= Self.longestDelay else {
                return add("the start in \(Int(Self.delay)) s is dropped, because the app slept")
            }
            try? await play(sound, mode, from: origin)
        }
    }

    /// At once: no start that was asked for so far may be heard later.
    func giveUpStarts() {
        dropCountdown()
        calls += 1
        isStartLatest = false
    }

    func stop() async {
        giveUpStarts()
        add("stop called")
        let begin = now()
        await player.stop()
        add("stop returned after \(seconds(since: begin))")
    }

    private func dropCountdown() {
        guard let countdown else { return }
        countdown.cancel()
        self.countdown = nil
        add("the start in \(Int(Self.delay)) s is dropped")
    }

    /// From the moment at which a check's sound rises.
    func beginCheck() {
        beginRun()
        isInCheck = true
        lockRowDue = nil
    }

    /// Nothing that comes later refers to a moment in the check.
    func endCheck() {
        guard isInCheck else { return }
        isInCheck = false
        lastLook = nil
        lockRowDue = nil
        beginRun()
    }

    /// The count of the rows starts at 0 again.
    func beginRun() {
        runStart = now()
        lastSign = runStart
    }

    private func play(_ sound: SignatureID, _ mode: ListeningMode, from origin: String) async throws
    {
        calls += 1
        let call = calls
        isStartLatest = true
        await beforePlay?()
        guard call == calls else {
            add("the start is dropped")
            throw CancellationError()
        }
        starts += 1
        let number = starts
        let name = mode == .overMusic ? "over music" : "alone"
        add(
            "start called: \(sound.rawValue), \(name), from \(origin), \(Self.build) build, \(outputs())"
        )
        error = nil
        let begin = now()
        do {
            try await player.start(signature: sound, mode: mode)
            add("start returned after \(seconds(since: begin)), \(outputs())")
        } catch {
            let text = Self.text(for: error)
            // The module says `noHeadphones` also if iOS refused the sound while headphones were there.
            add("start threw after \(seconds(since: begin)): \(text), \(outputs())")
            // Not in place of what a later start has to say.
            if number == starts { self.error = text }
            throw error
        }
        // The stop may have come to the player before this start did.
        if call != calls, !isStartLatest {
            await player.stop()
            add("the start had been given up: stopped again")
        }
    }

    // MARK: What it sees

    /// Reads `isPlaying` once. The app does so four times a second for as long as it runs.
    func look() async {
        let isPlaying = await player.isPlaying
        let time = now()
        if let lastLook, time - lastLook > Self.longestGap {
            // During a check no row has a length of time.
            let gap = isInCheck ? "a while" : seconds(since: lastLook)
            add("no look for \(gap): the app slept or was held up")
        }
        lastLook = time
        if isPlaying != self.isPlaying {
            self.isPlaying = isPlaying
            add("isPlaying \(isPlaying)" + (isPlaying ? ", \(outputs())\(grants())" : ""))
        }
        if time - lastSign >= Self.signInterval {
            lastSign = time
            // During a check, their number would tell how long it lasts.
            if !isInCheck {
                add("still running, isPlaying \(isPlaying)" + (isPlaying ? grants() : ""))
            }
        }
        if !isInCheck, let due = lockRowDue, time >= due {
            lockRowDue = nil
            add("\(Int(Self.lockDelay)) s after the lock, isPlaying \(isPlaying)\(grants())")
        }
        // Whatever plays by then, also after a stop that came too early for it.
        if isPlaying, time - limitStart >= Self.longestRun {
            add("\(Int(Self.longestRun / 60)) minutes are over: S4 stops by itself")
            await stop()
        }
    }

    /// Something that happened outside, with the time of this call.
    nonisolated func note(_ text: String) {
        let time = now()
        // In order, unlike a task for each.
        DispatchQueue.main.async {
            MainActor.assumeIsolated { self.add(text, at: time) }
        }
    }

    nonisolated func noteLock() {
        let time = now()
        note("iPhone locked")
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                // Not for a lock during a check, or from before the count began.
                guard !self.isInCheck, time >= self.runStart else { return }
                self.lockRowDue = time + Self.lockDelay
            }
        }
    }

    func add(_ text: String, at time: Double? = nil) {
        // A notice from just before the start of the run may get here after it.
        record(isInCheck ? .duringCheck : .seconds(max(0, (time ?? now()) - runStart)), text)
    }

    private func seconds(since begin: Double) -> String {
        String(format: "%.2f s", locale: Locale(identifier: "en_US_POSIX"), now() - begin)
    }

    /// The case of an error of ours, the domain and code of one of iOS.
    static func text(for error: any Error) -> String {
        guard type(of: error) is NSError.Type else { return String(describing: error) }
        let error = error as NSError
        return "\(error.domain) \(error.code)"
    }
}

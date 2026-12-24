import Foundation
import NightcueCore
import Observation

/// Passes the buttons on to the player of the module, and records what comes of it. It has no rule of its own
/// about when the sound may play.
@MainActor @Observable final class Probe {
    /// Time to lock the iPhone or to take a call, in seconds.
    static let delay = 15.0
    /// If the app wakes up later than this after that time, nobody expects the sound any more.
    static let longestDelay = 2.0
    static let lookInterval = 0.25
    static let signInterval = 60.0
    /// From here on a gap between two looks gets a row.
    static let longestGap = 2.0

    #if DEBUG
    static let build = "Debug"
    #else
    static let build = "Release"
    #endif

    /// As last read.
    private(set) var isPlaying = false
    /// Why the last start threw.
    private(set) var error: String?
    /// Whether a start in 15 s is on its way.
    var isCountingDown: Bool { countdown != nil }

    private var countdown: Task<Void, Never>?
    private let player: any StudySoundPlayer
    /// In seconds. Goes on while the phone sleeps.
    private let now: @Sendable () -> Double
    /// Only for tests. Not with a default closure: with Swift 6.3.3 a call to an async one can crash.
    private let sleep: (@Sendable (Double) async throws -> Void)?
    /// The buffer and the sample rate that iOS granted.
    private let grants: () -> String
    /// Seconds since the start of the run, and what happened.
    private let record: (Double, String) -> Void
    /// The app's launch, or the last press of a start.
    private var runStart: Double
    private var starts = 0
    private var lastLook: Double?
    private var lastSign: Double

    /// Starts nothing.
    init(
        player: any StudySoundPlayer, now: @escaping @Sendable () -> Double,
        sleep: (@Sendable (Double) async throws -> Void)? = nil,
        grants: @escaping () -> String = { "" },
        record: @escaping (Double, String) -> Void
    ) {
        self.player = player
        self.now = now
        self.sleep = sleep
        self.grants = grants
        self.record = record
        let start = now()
        runStart = start
        lastSign = start
        record(0, "the app was launched, \(Self.build) build")
    }

    // MARK: Buttons and actions

    func start(_ sound: SignatureID, _ mode: ListeningMode, from origin: String) async throws {
        dropCountdown()
        beginRun()
        try await play(sound, mode, from: origin)
    }

    func startLater(_ sound: SignatureID, _ mode: ListeningMode, from origin: String) {
        dropCountdown()
        beginRun()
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

    func stop() async {
        dropCountdown()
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

    private func beginRun() {
        runStart = now()
        lastSign = runStart
    }

    private func play(_ sound: SignatureID, _ mode: ListeningMode, from origin: String) async throws
    {
        starts += 1
        let number = starts
        let name = mode == .overMusic ? "over music" : "alone"
        add("start called: \(sound.rawValue), \(name), from \(origin), \(Self.build) build")
        error = nil
        let begin = now()
        do {
            try await player.start(signature: sound, mode: mode)
            add("start returned after \(seconds(since: begin))")
        } catch {
            let text = Self.text(for: error)
            add("start threw after \(seconds(since: begin)): \(text)")
            // Not in place of what a later start has to say.
            if number == starts { self.error = text }
            throw error
        }
    }

    // MARK: What it sees

    /// Reads `isPlaying` once. The app does so four times a second for as long as it runs.
    func look() async {
        let isPlaying = await player.isPlaying
        let time = now()
        if let lastLook, time - lastLook > Self.longestGap {
            add("no look for \(seconds(since: lastLook)): the app slept or was held up")
        }
        lastLook = time
        if isPlaying != self.isPlaying {
            self.isPlaying = isPlaying
            add("isPlaying \(isPlaying)" + (isPlaying ? grants() : ""))
        }
        if time - lastSign >= Self.signInterval {
            lastSign = time
            add("still running, isPlaying \(isPlaying)")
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

    private func add(_ text: String, at time: Double? = nil) {
        // A notice from just before the start of the run may get here after it.
        record(max(0, (time ?? now()) - runStart), text)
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

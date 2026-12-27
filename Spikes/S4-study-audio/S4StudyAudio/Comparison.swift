import Foundation
import NightcueCore
import Observation

/// What is the same or different between two parts.
struct Setting: Equatable, Sendable {
    enum Session: Sendable { case night, study }
    var session: Session
    var isInputOpen: Bool

    var text: String {
        switch session {
        case .night: "night's session, input \(isInputOpen ? "open" : "closed")"
        case .study: "study session, input closed"
        }
    }
}

enum ComparisonKind: String, CaseIterable {
    /// The night's session with an open and with a closed input.
    case input = "input open or closed"
    /// To know how large a difference sounds: the night's session and that of the study sound.
    case session = "night or study session"

    var settings: [Setting] {
        switch self {
        case .input:
            [
                Setting(session: .night, isInputOpen: true),
                Setting(session: .night, isInputOpen: false),
            ]
        case .session:
            [
                Setting(session: .night, isInputOpen: false),
                Setting(session: .study, isInputOpen: false),
            ]
        }
    }

    /// Three pairs, each in an order of its own. So sometimes nothing changes from one part to the next.
    func order(using random: inout some RandomNumberGenerator) -> [Setting] {
        (0..<3).flatMap { _ in settings.shuffled(using: &random) }
    }
}

/// What Ryan heard from one part to the next.
enum Impression: String, CaseIterable {
    case quieter, same, louder, unsure
}

/// The sound, the session and the input, for the comparison alone.
@MainActor protocol ComparisonHardware: AnyObject {
    var isMicrophoneAllowed: Bool { get }
    var isOtherAudioPlaying: Bool { get }
    /// Whether the engine still runs.
    var isSounding: Bool { get }
    /// Whether an open input has delivered samples just now, or it is closed.
    var isInputAsWanted: Bool { get }
    /// The channels and the sample rate of the output.
    var format: String { get }
    var outputs: [OutputMemory.Output] { get }
    /// Port types only.
    var inputs: String { get }
    /// Ends what was there. Returns with a silent sound that is ready, once the input is fully open or closed.
    func prepare(_ setting: Setting, _ sound: SignatureID, level: Double) async throws
    /// Lets the sound in, softly.
    func play()
    /// Returns once it is silent.
    func fadeOut() async
    /// At once.
    func end()
}

/// Plays one sound at one level in six parts. Which part had what stays hidden until Ryan has said what he heard.
@MainActor @Observable final class Comparison {
    static let partLength = 5.0
    /// Between all parts, also where nothing changes. Longer if iOS needs longer.
    static let shortestSilence = 0.3
    static let lookInterval = 0.1
    /// From one look to the next during a part. After a longer one nobody knows what was heard.
    static let longestGap = 1.0
    /// The same for a trial, and for the silence before a part.
    static let longestSilence = 10.0
    /// In dBFS. Well below the limit of -20.
    static let levelInHeadphones = -50.0
    static let levelOnSpeaker = -35.0

    enum Failure: Error {
        case microphoneNotAllowed, otherAudio, outputsChanged, engineStopped, inputSilent, frozen
    }

    /// 1 to 6 while it plays.
    private(set) var part: Int?
    private(set) var isRunning = false
    /// Whether it waits for what Ryan has heard. Until then the rows aren't in the record.
    private(set) var isAsking = false
    private(set) var message = ""
    /// One for each step from a part to the next.
    var impressions: [Impression] = []
    /// Whether anything on the screen could give the order away.
    var isHidden: Bool { isRunning || isAsking }

    private let hardware: any ComparisonHardware
    private let describe: ([OutputMemory.Output]) -> String
    private let add: (String) -> Void
    private let now: @Sendable () -> Double
    private let sleep: (@Sendable (Double) async throws -> Void)?
    private let order: (ComparisonKind) -> [Setting]
    private var task: Task<Void, Never>?
    private var rows: [String] = []
    private var played: [Setting] = []
    private var reasonToStop: String?
    /// Grows with every start and every stop from outside. Only the latest start goes on.
    private var calls = 0
    /// Ends the study sound and a check, once a start is on its way.
    var beforeStart: (() async -> Void)?

    init(
        hardware: any ComparisonHardware, describe: @escaping ([OutputMemory.Output]) -> String,
        now: @escaping @Sendable () -> Double,
        sleep: (@Sendable (Double) async throws -> Void)? = nil,
        order: @escaping (ComparisonKind) -> [Setting] = {
            var random = SystemRandomNumberGenerator()
            return $0.order(using: &random)
        },
        add: @escaping (String) -> Void
    ) {
        self.hardware = hardware
        self.describe = describe
        self.now = now
        self.sleep = sleep
        self.order = order
        self.add = add
    }

    /// From this call on a stop ends it, also while the other sounds are still being ended.
    func start(_ kind: ComparisonKind, _ sound: SignatureID) async {
        calls += 1
        let call = calls
        endNow(because: "another start")
        await task?.value
        guard call == calls else { return }
        save()
        (isRunning, message, reasonToStop, played, rows) = (true, "", nil, [], [])
        let order = order(kind)
        task = Task {
            do {
                // Given up before its first turn: what was asked for since then stays.
                try Task.checkCancellation()
                await beforeStart?()
                try Task.checkCancellation()
                try await run(kind, sound, order)
                hardware.end()
                rows.append("comparison done")
                impressions = Array(repeating: .unsure, count: max(0, played.count - 1))
                isAsking = true
            } catch {
                hardware.end()
                let text =
                    reasonToStop.map { "stopped by \($0)" } ?? "failed: \(Probe.text(for: error))"
                message = "The comparison was \(text)"
                rows.append("comparison \(text)")
                write()
            }
            (part, isRunning) = (nil, false)
        }
    }

    /// Silent at once. Returns when nothing of it is left.
    func stop(because reason: String) async {
        giveUp(because: reason)
        await task?.value
    }

    /// At once: no start that was asked for so far may be heard later.
    func giveUp(because reason: String) {
        calls += 1
        endNow(because: reason)
    }

    private func endNow(because reason: String) {
        guard isRunning, let task else { return }
        if reasonToStop == nil { reasonToStop = reason }
        task.cancel()
        hardware.end()
    }

    /// Writes the order and what Ryan has heard into the record.
    func save() {
        guard isAsking else { return }
        for (index, impression) in impressions.enumerated() {
            let change =
                played[index] == played[index + 1] ? "nothing changed" : "changed"
            rows.append(
                "part \(index + 1) to \(index + 2): \(change), heard: \(impression.rawValue)")
        }
        isAsking = false
        write()
    }

    private func write() {
        rows.forEach(add)
        rows = []
    }

    private func run(_ kind: ComparisonKind, _ sound: SignatureID, _ order: [Setting]) async throws
    {
        guard hardware.isMicrophoneAllowed else { throw Failure.microphoneNotAllowed }
        guard !hardware.isOtherAudioPlaying else { throw Failure.otherAudio }
        // Once each without a sound, to know how long iOS needs. A silence that is longer only where something
        // changes would tell where.
        var silence = Self.shortestSilence
        var outputs: [OutputMemory.Output] = []
        var level = Self.levelInHeadphones
        var last = now()
        for setting in kind.settings {
            let begin = now()
            try await hardware.prepare(setting, sound, level: level)
            try Task.checkCancellation()
            try notice(&last, within: Self.longestSilence)
            silence = max(silence, now() - begin)
            let new = hardware.outputs
            rows.append(
                "\(setting.text): \(describe(new)), input in use \(hardware.inputs), "
                    + hardware.format)
            guard !new.isEmpty, outputs.isEmpty || new == outputs else {
                throw Failure.outputsChanged
            }
            outputs = new
        }
        if RiseRule.isOwnSpeaker(outputs.map(\.type)) { level = Self.levelOnSpeaker }
        rows.insert(
            "comparison: \(kind.rawValue), \(sound.rawValue) at \(Int(level)) dBFS, \(Probe.build) build",
            at: 0)
        for (index, setting) in order.enumerated() {
            let begin = now()
            try await hardware.prepare(setting, sound, level: level)
            try await wait(until: begin + silence)
            // From the last look at the part before.
            try notice(&last, within: Self.longestSilence)
            silence = max(silence, now() - begin)
            try check(outputs)
            let time = CheckProbe.number(now() - begin, digits: 2)
            part = index + 1
            played.append(setting)
            rows.append(
                "part \(index + 1): \(setting.text), input in use \(hardware.inputs), after \(time) s of silence"
            )
            hardware.play()
            let end = now() + Self.partLength
            var hasOtherAudio = false
            while now() < end {
                try await wait(until: min(end, now() + Self.lookInterval))
                try notice(&last, within: Self.longestGap)
                try check(outputs)
                hasOtherAudio = hasOtherAudio || hardware.isOtherAudioPlaying
            }
            try notice(&last, within: Self.longestGap)
            // Only recorded: nobody knows yet whether iOS counts S4's own engines too.
            if hasOtherAudio { rows.append("part \(index + 1): iOS says that other audio plays") }
            await hardware.fadeOut()
            try Task.checkCancellation()
        }
    }

    /// Throws if S4 stood still since the last look.
    private func notice(_ last: inout Double, within longest: Double) throws {
        let time = now()
        guard time - last <= longest else { throw Failure.frozen }
        last = time
    }

    private func check(_ outputs: [OutputMemory.Output]) throws {
        guard hardware.outputs == outputs else { throw Failure.outputsChanged }
        guard hardware.isSounding else { throw Failure.engineStopped }
        guard hardware.isInputAsWanted else { throw Failure.inputSilent }
    }

    private func wait(until time: Double) async throws {
        try Task.checkCancellation()
        let left = time - now()
        guard left > 0 else { return }
        if let sleep { try await sleep(left) } else { try await Task.sleep(for: .seconds(left)) }
        try Task.checkCancellation()
    }
}

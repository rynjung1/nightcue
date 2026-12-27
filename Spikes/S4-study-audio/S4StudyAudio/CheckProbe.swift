import Foundation
import NightcueAudio
import NightcueCore
import Observation

/// What Ryan says about where the sound comes from.
enum CheckSource: String, CaseIterable {
    case earbuds
    case half = "speaker, 0.5 m"
    case one = "speaker, 1 m"
    case two = "speaker, 2 m"

    var source: SoundSource {
        switch self {
        case .earbuds: .earbuds
        case .half: .speaker(distanceMeters: 0.5)
        case .one: .speaker(distanceMeters: 1)
        case .two: .speaker(distanceMeters: 2)
        }
    }
}

/// What Ryan says about a call, as S4 can't know it.
enum CallState: String, CaseIterable {
    case none = "no call"
    case rings = "it rings"
    case on = "call on"
}

/// Where the fast part of the rise ends. A copy of the module's rule, which isn't public. A test compares them.
enum RiseRule {
    static let inHeadphones = -65.0

    static func slowFrom(_ source: SoundSource, outputs: [String]) -> Double {
        let level: Double
        switch source {
        case .earbuds: level = inHeadphones
        case .speaker(let distance):
            level =
                distance.isFinite && distance > 0
                ? min(max(-55 + 6 * log2(distance), -65), -35) : -65
        }
        return isOwnSpeaker(outputs) ? level : min(level, inHeadphones)
    }

    static func isOwnSpeaker(_ types: [String]) -> Bool {
        !types.isEmpty && types.allSatisfy { $0 == "Speaker" || $0 == "Receiver" }
    }
}

/// Passes the buttons on to the module's hearing check, and records what iOS does.
///
/// The level that was heard is only shown. The time from `begin` to the tap would give it away too, because the rise is
/// known. So the count of the record starts anew when a check ends, no row during one has a time, and the looks at the
/// outputs are recorded only for a check that ended without a level. The part of the rise is recorded only once for each
/// kind of check, and never for the phone's own speaker, where its limit depends on the distance: several limits and the
/// differences together would narrow the level down.
@MainActor @Observable final class CheckProbe {
    /// When the outputs are read after `begin` has returned, in seconds.
    static let looks = [0, 0.1, 0.5, 2, 5]
    /// As for the study sound.
    static let longestRun = Probe.longestRun

    /// What S4 reads from the phone. No names and no ids.
    struct Phone {
        var outputs: () -> String
        var outputTypes: () -> [String]
        var inputs: () -> String
        var isOtherAudioPlaying: () -> Bool
        /// Any thread: iOS may take its time.
        var permission: @Sendable () -> String
    }

    /// Of the last check. Only for the screen.
    private(set) var level: Double?
    private(set) var message = ""
    private(set) var isRunning = false

    private struct Kind: Hashable {
        let sound: SignatureID
        let source: SoundSource
        let outputs: String
        let isOwnSpeaker: Bool
    }

    private let check: any HearingCheck
    private let probe: Probe
    private let phone: Phone
    private let now: @Sendable () -> Double
    private let sleep: (@Sendable (Double) async throws -> Void)?
    /// The first level of each kind of check, for as long as the app runs.
    private var first: [Kind: Double] = [:]
    private var kind: Kind?
    private var slowFrom = RiseRule.inHeadphones
    private var begins = 0
    private var begun = 0.0
    private var permissionQuestions = 0
    private var looking: Task<Void, Never>?
    /// What the looks have found. In the record only once the check has ended without a level.
    private var looks: [String] = []
    /// Whether `begin` of the module has returned.
    private var hasBegun = false
    /// Ends the comparison, once a check is on its way.
    var beforeBegin: (() async -> Void)?

    init(
        check: any HearingCheck, probe: Probe, phone: Phone, now: @escaping @Sendable () -> Double,
        sleep: (@Sendable (Double) async throws -> Void)? = nil
    ) {
        self.check = check
        self.probe = probe
        self.phone = phone
        self.now = now
        self.sleep = sleep
    }

    /// Notes what iOS allows and how long the answer took.
    func notePermission() async {
        permissionQuestions += 1
        let number = permissionQuestions
        let (permission, now) = (phone.permission, now)
        let (answer, time) = await Task.detached {
            let begin = now()
            let answer = permission()
            return (answer, now() - begin)
        }.value
        let which = number == 1 ? "first question" : "question \(number)"
        let text = Self.number(time * 1000, digits: 2)
        probe.add("microphone \(answer), \(which) answered in \(text) ms")
    }

    func begin(_ sound: SignatureID, _ source: CheckSource, call: CallState) async {
        end()
        // Their sound would end the check.
        probe.giveUpStarts()
        probe.beginRun()
        begins += 1
        let number = begins
        (level, message) = (nil, "It begins")
        (begun, isRunning) = (now(), true)
        await beforeBegin?()
        guard number == begins else { return }
        await notePermission()
        guard number == begins else { return }
        let other = phone.isOtherAudioPlaying() ? "other audio" : "no other audio"
        probe.add(
            "check called: \(sound.rawValue), \(source.rawValue), \(call.rawValue), \(other), \(Probe.build) build, \(phone.outputs()), input \(phone.inputs())"
        )
        let start = now()
        do {
            try await check.begin(signature: sound, source: source.source)
        } catch {
            let text = Probe.text(for: error)
            probe.add(
                "begin threw after \(seconds(since: start)): \(text), \(call.rawValue), \(phone.outputs())"
            )
            guard number == begins else { return }
            (isRunning, message) = (false, "It didn't begin: \(text)")
            // An older `begin` may have come to the module after this one, and rise.
            await check.cancel()
            return
        }
        guard number == begins else {
            // The cancel may have come to the module before this `begin` did. A newer check stays.
            guard !isRunning else { return }
            probe.add("begin returned after its cancel: cancelled again")
            return await check.cancel()
        }
        probe.add("begin returned after \(seconds(since: start)), \(call.rawValue)")
        // From here on the count is that of the rise.
        probe.beginCheck()
        hasBegun = true
        message = "The sound rises"
        let types = phone.outputTypes()
        kind = Kind(
            sound: sound, source: source.source, outputs: phone.outputs(),
            isOwnSpeaker: RiseRule.isOwnSpeaker(types))
        slowFrom = RiseRule.slowFrom(source.source, outputs: types)
        look(from: now())
    }

    private func look(from begin: Double) {
        looks = []
        looking = Task {
            for time in Self.looks {
                let left = begin + time - now()
                if left > 0 {
                    if let sleep {
                        try? await sleep(left)
                    } else {
                        try? await Task.sleep(for: .seconds(left))
                    }
                }
                guard !Task.isCancelled else { return }
                let what = "\(phone.outputs()), input \(phone.inputs())"
                looks.append("\(seconds(since: begin)) after begin: \(what)")
            }
        }
    }

    /// "I hear it".
    func heard() async {
        guard hasBegun else {
            // The module has nothing to answer yet, and would let the sound rise.
            guard isRunning else { return }
            probe.add("tapped before begin returned")
            return await cancel()
        }
        let (kind, slowFrom, looks) = (kind, slowFrom, looks)
        // Not yet: how many there are would tell how early the tap was.
        self.looks = []
        end()
        begins += 1
        let number = begins
        do {
            let level = try await check.heard().value
            probe.add(rowOfTap(level, kind, slowFrom: slowFrom))
            guard number == begins else { return }
            (self.level, message) = (level, "Heard")
        } catch {
            let text = Probe.text(for: error)
            looks.forEach { probe.add($0) }
            probe.add("heard, but no level: \(text), \(phone.outputs())")
            guard number == begins else { return }
            (level, message) = (nil, "No level: \(text)")
        }
    }

    /// Not the level itself: how far it is from the first check like this, and of the first, which part of the rise it
    /// was in.
    private func rowOfTap(_ level: Double, _ kind: Kind?, slowFrom: Double) -> String {
        guard let kind else { return "heard" }
        guard let old = first[kind] else {
            first[kind] = level
            guard !kind.isOwnSpeaker else {
                return "heard, the first check like this"
            }
            let part = level < slowFrom ? "fast" : "slow"
            return "heard in the \(part) part, the first check like this"
        }
        let change = level - old
        let sign = change < 0 ? "" : "+"
        return
            "heard, \(sign)\(Self.number(change, digits: 1)) dB from the first check like this"
    }

    func cancel() async { await cancelNow().value }

    /// Ends the check here at once. The task has told the module, unless a newer call does.
    @discardableResult func cancelNow() -> Task<Void, Never> {
        let wasRunning = isRunning
        end()
        begins += 1
        if wasRunning {
            probe.add("cancel called")
            message = "Cancelled"
        }
        let number = begins
        return Task {
            guard number == begins else { return }
            await check.cancel()
        }
    }

    /// Before the module is told, so that no row after it shows how long the sound rose.
    private func end() {
        looking?.cancel()
        looking = nil
        kind = nil
        hasBegun = false
        isRunning = false
        // Does nothing to the count of the study sound.
        probe.endCheck()
        // Without a level there is nothing to tell.
        looks.forEach { probe.add($0) }
        looks = []
    }

    /// The app calls it four times a second.
    func look() async {
        guard isRunning, now() - begun >= Self.longestRun else { return }
        await cancel()
        probe.add("\(Int(Self.longestRun / 60)) minutes are over: S4 ends the check")
    }

    private func seconds(since begin: Double) -> String {
        "\(Self.number(now() - begin, digits: 2)) s"
    }

    static func number(_ value: Double, digits: Int) -> String {
        String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}

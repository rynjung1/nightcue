import Foundation
import NightcueCore
import Synchronization

/// Why a sound didn't start, or a claim was refused.
enum AudioRefusal: Error, Equatable {
    /// A hearing check or a night has the audio, or the use can't be claimed.
    case inUse
    case unknownSound
    /// After the call of `start`, an output was lost, something took the audio, or somebody stopped the
    /// sound.
    case cancelled
    /// No headphones came in time, or they didn't stay.
    case noHeadphones
    /// The engine runs, but doesn't ask for sound, or no longer does.
    case silentEngine
    /// iOS didn't answer in time.
    case tooSlow
}

/// Who has the audio. Only the claim that is in force can give it back.
struct AudioClaim: Sendable {
    let use: AudioUse
    fileprivate let id: Int
}

/// Owns all audio: who may use it, what plays, and when that must stop.
///
/// Every start, stop, claim and release is one block on `queue`, so they run one after another and never on
/// the main thread. What must take effect at once doesn't wait for the queue: a notice, a stop and a claim
/// silence the sound on their own thread, and cancel every start that was called before them. The block that
/// follows only cleans up, and only what is over.
///
/// A call to iOS may hang, and then `queue` stands still. So a start and a stop only wait for a limited time for
/// their block. A start that gives up silences itself and all older ones for good. Its block cleans up after
/// itself once iOS answers, before a later start has its turn.
///
/// The study sound plays only in headphones. Its engine starts behind a closed gate, in digital silence, and
/// the gate opens only for outputs that are all headphones. A start without them waits a little, on `queue`:
/// whatever wants the audio next ends that wait first.
///
/// A loop that plays and loses its headphones or its engine is silent at once. If the output moves to other
/// headphones soon, it goes on there, behind a new gate and after the same kind of wait. The same headphones
/// don't bring it back: taking them out for a moment is how one stops a sound. Nor does the loop go to
/// Bluetooth or USB from another kind of headphones: that could be a loudspeaker in the room or in a dock.
///
/// The hearing check plays only in the phone's own output or only in headphones, and any change ends it for good. It has the
/// claim for as long as its sound is on record: both begin and end in one block on `queue`.
///
/// A night plays only in the outputs of the last check that was answered, if nothing has changed since. It has the claim
/// from its turn on `queue` until its clean-up there. Whatever disturbs it silences it on the thread of the notice, for the
/// rest of the night. So does its end, and a later night never waits for more than the clean-up.
final class AudioOwner: Sendable {
    /// A stop halts the engine after this long, in seconds, even if the fade was never rendered.
    private static let longestFade = 0.1

    /// After this long a start gives up, in seconds from its call, whatever it waits for. The contract says 5;
    /// the rest is for the fade and for a busy phone.
    static let longestStart = 4.5
    /// The same for a stop, whose sound is off long before. The contract says 1.
    static let longestStop = 0.8
    /// The same for the first look at the outputs. It blocks the thread of the call.
    private static let longestLook = 1.0
    /// The same for a tap: half of it for the outputs, and then the rest. The brief says 1 s.
    static let longestTap = 0.8
    /// The same after a notice. Without an answer nobody knows where the loop plays: perhaps from the speaker.
    /// So then it is lost. Shorter if iOS says that an output is gone. The silence comes with the next buffer
    /// after that, so the 0.05 s of the contract hold only if iOS answers.
    static let longestDoubt = 0.25
    static let longestDoubtAfterLoss = 0.04
    /// The same for the question whether the loop plays.
    static let longestAnswer = 0.4

    /// How long a start waits for headphones, in seconds.
    static let headphoneWait = 3.0
    /// How long headphones that come during the wait must stay before they get the sound, in seconds. Also
    /// counted from the start of a new engine, because iOS may halt one more than once while it switches.
    static let steadyTime = 0.5
    /// How long after the loss of its headphones a loop may be heard again in others, in seconds.
    static let longestMove = 2.0
    /// So long before that it must be let out, in seconds, so that it is heard in time.
    private static let openingTime = 0.1
    /// How often the wait looks at the outputs and at what may end it, in seconds.
    private static let lookInterval = 0.02
    /// From one engine to the next during the wait, in seconds.
    private static let engineInterval = 0.2
    /// How long an engine may take to ask for the sound, in seconds.
    private static let longestSilence = 1.0
    /// A loop that wasn't rendered for longer than this isn't playing, in seconds.
    private static let longestGap = 0.5
    /// How often a hearing check looks for what iOS doesn't report, in seconds.
    private static let checkInterval = 0.25
    /// A hearing check whose engine stands still for longer is over, in seconds. Its gate lets nothing out any more,
    /// and the watcher gives the audio back, also if the engine never asks again.
    static let longestStall = 1.0
    /// After this long a cue that hasn't begun is given up, in seconds from its call. The brief says 2.
    static let longestCueStart = 1.8

    /// What a start remembers from the moment it was called.
    private struct Ticket {
        let use: AudioUse
        /// The number of the start, in the order of the calls. A newer one ends the wait for headphones, and
        /// an older one that has its turn later isn't heard. A check has a number of its own kind, and
        /// ends with the next `begin` or `cancel`.
        let number: Int
        /// How many stops there were, and how many losses. One more of either, and the start must not be
        /// heard. While it waits for headphones it has nothing to lose yet.
        let stops: Int
        let interruptions: Int
        var losses: Int
        /// Nil if iOS didn't tell in time.
        let outputs: Set<AudioOutput>?
        /// When the start gives up.
        let end: ContinuousClock.Instant
        /// Whether its task was cancelled before the start returned.
        let isCancelled: Flag

        var isCheck: Bool { use == .hearingCheck }
        var mustWait: Bool { !isCheck && !AudioOwner.areHeadphones(outputs ?? []) }
    }

    /// Set once, from any thread.
    private final class Flag: Sendable {
        private let value = Atomic(false)
        private let action = Mutex<(@Sendable () -> Void)?>(nil)

        func set() {
            value.store(true, ordering: .sequentiallyConsistent)
            act()
        }
        var isSet: Bool { value.load(ordering: .sequentiallyConsistent) }

        /// Runs `body` once the flag is set, or now if it is.
        func whenSet(_ body: @escaping @Sendable () -> Void) {
            action.withLock { $0 = body }
            if isSet { act() }
        }
        private func act() {
            action.withLock { action in
                defer { action = nil }
                return action
            }?()
        }
    }

    /// A loop on its way to other headphones.
    private struct Move {
        let ticket: Ticket
        let signature: SignatureID
        let level: DBFS
        let old: Set<AudioOutput>
        let start: ContinuousClock.Instant

        /// Headphones, and none of the old ones, whatever type iOS gives them now. Wired ones always,
        /// others only from the same kind.
        func leads(to new: Set<AudioOutput>) -> Bool {
            let isAllowed = new.allSatisfy { output in
                output.connection == .wired
                    || old.allSatisfy { $0.connection == output.connection }
            }
            return isAllowed && AudioOwner.areHeadphones(new)
                && Set(old.map(\.id)).isDisjoint(with: new.map(\.id))
        }
    }

    private struct Sound {
        let signature: SignatureID
        let level: DBFS
        var rise: SoundRise?
        /// Of a check: the outputs right after our own activation. Only in these it may come out.
        var settledOutputs: Set<AudioOutput>?
        /// Of a check: whether our own activation runs, and changed outputs are no loss.
        var isActivating: Bool { ticket.isCheck && ticket.losses == .max }
        var ticket: Ticket
        /// Whether it waits for headphones, behind a closed gate.
        var isWaiting: Bool
        /// Whether it is a loop that has played before, on its way to other headphones.
        var isMoving = false
        /// It must have begun by then, or it isn't heard.
        let end: ContinuousClock.Instant
        /// The number of its present engine. Nil until it has one.
        var engine: Int?
        /// Nil while the sound is still being made.
        var gate: SoundGate?
        /// The headphones it plays in, or any outputs for a check. Nil until the gate opens.
        var outputs: Set<AudioOutput>?
        var isLost = false
        /// When it was lost, if it was playing by then, or moving and already let out. If a notice told it, when
        /// that came, and not when iOS had answered.
        var lostAt: ContinuousClock.Instant?
        /// Whether its engine halted while it waited.
        var needsEngine = false
        /// Whether something stopped the engine, or took the audio away from it.
        var hasLostItsEngine = false
        /// Whether its start is done.
        var hasStarted = false
        /// Whether somebody has heard this check, and the answer is on its way. It cleans up itself.
        var isBeingAnswered = false
    }

    /// One night, from the call that begins it until its clean-up.
    private final class Night: Sendable {
        /// When its beginning gives up.
        let end = ContinuousClock.now + .seconds(AudioOwner.longestStart)
        let isOver = Flag()
        /// Whether session or engine may be in use for it, and what the engine renders.
        let audio = Mutex<(isTaken: Bool, gate: NightGate?)>((false, nil))
        private let sounds = Mutex<[SignatureID: [Float]]>([:])

        /// Makes it only once, because that takes a moment.
        func samples(for signature: SignatureID, sampleRate: Double) -> [Float]? {
            if let sound = sounds.withLock({ $0[signature] }) { return sound }
            let sound = SignatureCatalog.samples(for: signature, sampleRate: sampleRate)
            sounds.withLock { $0[signature] = sound }
            return sound
        }
    }

    /// The night that is in progress, or on its way.
    private struct Tonight {
        let night: Night
        /// Nil until its sound is made.
        var gate: NightGate?
        /// The number of its engine.
        var engine: Int?
        /// Those after our own activation, and the reading that found them. Nil until then.
        var outputs: Set<AudioOutput>?
        var reading = 0
        var hasStarted = false
        /// Never cleared.
        var isDisturbed = false
    }

    private struct State {
        /// The hearing check or the night that has the audio.
        var claim: AudioClaim?
        var claims = 0
        /// Claims that were called and haven't had their turn.
        var claimsOnTheWay = 0
        var sound: Sound?
        /// Grows with every call of a start.
        var starts = 0
        /// Grows with every call of a check's `begin` and `cancel`.
        var checks = 0
        /// The flags of all `begin` since the last of these calls.
        var begins: [Flag] = []
        /// The outputs of the last check that was answered.
        var lastCheckedOutputs: Set<AudioOutput>?
        /// Grows whenever the outputs change, or may have changed. Speaker and receiver count as one, because our own
        /// sessions switch between them.
        var changes = 0
        /// The number of changes, and of readings, when that check was answered.
        var checkedChanges = 0
        var checkedReading = 0
        /// Whether a night may play: a check was answered, and nothing has changed since.
        var isCheckValid: Bool { lastCheckedOutputs != nil && changes == checkedChanges }
        var tonight: Tonight?
        /// The newest start that has had its turn on `queue`.
        var newestTurn = 0
        /// The newest start that gave up. It and all older ones are over.
        var givenUp = 0
        /// Grows with every engine, and is its number.
        var engines = 0
        /// Grows with every stop, claim, call and services reset.
        var stops = 0
        /// Grows with every call and services reset. Unlike a stop of the study sound, they end a check.
        var interruptions = 0
        /// Grows whenever headphones go.
        var losses = 0
        /// The notices that are still waiting for the outputs: when they came, the numbers of their readings, and
        /// whether they said that an output is gone.
        var openNotices: [(arrival: ContinuousClock.Instant, reading: Int, isGone: Bool)] = []
        /// Whether one that said so got no answer in time, until a newer reading.
        var isGoneWithoutAnswer = false
        /// Whether an output is said to be gone, and nobody knows yet which.
        var mayHaveLostOutput: Bool { isGoneWithoutAnswer || openNotices.contains(where: \.isGone) }
        /// Whether `outputs` may be from before such a notice.
        var isOutdated: Bool { openNotices.contains { $0.reading > lastReading } }
        /// The outputs as last seen by a start or a notice. Empty while nobody knows them.
        var outputs: Set<AudioOutput> = []
        /// Those from before a notice that got no answer in time, until a newer reading.
        var doubted: Set<AudioOutput> = []
        /// Grows with every such notice.
        var doubts = 0
        /// Changes whenever headphones must show anew that they stay.
        var breaks: Int { losses + doubts }
        /// Grows with every reading of the outputs that begins, and is its number.
        var readings = 0
        /// The reading that `outputs` comes from.
        var lastReading = 0

        /// `hasSounded` is false until the gate opens. Such a start gives way to a claim, whichever was
        /// called first: a check or a night must not wait behind it. `hasStarted` is false until the start
        /// is done. Until then a newer start ends it, even if that one fails.
        func isOver(
            _ ticket: Ticket, isWaiting: Bool, hasSounded: Bool, hasStarted: Bool
        ) -> Bool {
            if ticket.isCancelled.isSet { return true }
            if ticket.isCheck {
                return ticket.number < checks || ticket.interruptions < interruptions
                    || ticket.losses < losses
            }
            if ticket.stops < stops || ticket.number <= givenUp { return true }
            if claimsOnTheWay > 0, !hasSounded { return true }
            if !hasStarted, ticket.number < starts { return true }
            return !isWaiting && ticket.losses < losses
        }

        /// Whether the sound was silenced for good, and only waits to be cleaned up.
        var isSoundOver: Bool {
            guard let sound else { return false }
            return sound.isLost
                || isOver(
                    sound.ticket, isWaiting: sound.isWaiting, hasSounded: sound.outputs != nil,
                    hasStarted: sound.hasStarted)
        }

        /// The way of a lost loop to other headphones, unless something has ended it since.
        var move: Move? {
            guard let sound, let start = sound.lostAt, let old = sound.outputs,
                !isOver(sound.ticket, isWaiting: true, hasSounded: false, hasStarted: false)
            else { return nil }
            return Move(
                ticket: sound.ticket, signature: sound.signature, level: sound.level, old: old,
                start: start)
        }

        /// Ends the study sound.
        mutating func cancelStudy() {
            stops += 1
            if claim == nil { sound?.gate?.stop() }
        }

        mutating func announceClaim() {
            cancelStudy()
            claimsOnTheWay += 1
        }

        /// Silences the night for good.
        mutating func disturbNight() {
            tonight?.isDisturbed = true
            tonight?.gate?.stop()
        }

        /// Nobody can tell whether the outputs are still the same.
        mutating func loseTrack() {
            changes += 1
            disturbNight()
        }

        /// Compares a reading with what is known. Also one that comes late: the outputs may have been others for a while.
        private mutating func compare(_ new: Set<AudioOutput>, reading: Int) {
            let isChange =
                reading > min(lastReading, checkedReading)
                && AudioOwner.asOnePhone(new) != AudioOwner.asOnePhone(outputs)
            let isElsewhere = tonight.map { tonight in
                reading > tonight.reading && tonight.outputs.map { $0 != new } == true
            }
            // Also for a night that began before the answer came.
            if isChange || isElsewhere == true { loseTrack() }
        }

        /// The night if it has begun, or else throws.
        func startedNight() throws -> (tonight: Tonight, gate: NightGate) {
            guard let tonight, tonight.hasStarted, let gate = tonight.gate else {
                throw NightAudioError.notRunning
            }
            return (tonight, gate)
        }

        /// The same if cues may sound.
        func cueNight() throws -> (tonight: Tonight, gate: NightGate) {
            let night = try startedNight()
            guard !night.tonight.isDisturbed else { throw NightAudioError.cuesBlocked }
            return night
        }

        /// Called before the outputs are read, for the number of the reading.
        mutating func beginReading() -> Int {
            readings += 1
            return readings
        }

        /// The check that is on record, if any, also if it is over by now.
        var check: Sound? { sound?.ticket.isCheck == true ? sound : nil }

        mutating func loseSound() {
            // A check never goes on in other headphones.
            if let sound, !sound.isLost, !sound.ticket.isCheck,
                sound.hasStarted || (sound.isMoving && !sound.isWaiting)
            {
                self.sound?.lostAt = openNotices.map(\.arrival).min() ?? .now
            }
            sound?.isLost = true
            sound?.gate?.stop()
        }

        /// iOS didn't tell the outputs in time after a notice. Unless a newer reading has told them since, every
        /// one that began before counts for nothing, and a sound that is out is lost. A start whose sound isn't
        /// out yet needs a newer reading. If that finds the same headphones, it goes on, even if they were gone
        /// for a moment. Returns whether the sound was lost by it.
        mutating func loseOutputs(reading: Int) -> Bool {
            guard reading > lastReading else { return false }
            lastReading = reading
            doubted.formUnion(outputs)
            outputs = []
            doubts += 1
            // Without a fade, which others might hear. Also if a stop is just fading out.
            sound?.gate?.close()
            guard !isSoundOver, sound?.outputs != nil else { return false }
            loseSound()
            return true
        }

        /// Takes note of the outputs, whether a notice or a start has read them: iOS moves the sound before
        /// it says so. A reading that began before the last one on record may be outdated, and changes nothing.
        /// Returns whether the sound was lost by it.
        mutating func see(_ new: Set<AudioOutput>, reading: Int) -> Bool {
            compare(new, reading: reading)
            guard reading > lastReading else { return false }
            lastReading = reading
            let own = isSoundOver ? nil : sound?.outputs
            let old = outputs.union(doubted).union(own ?? [])
            if AudioOwner.isLoss(from: old, to: new) { losses += 1 }
            outputs = new
            doubted = []
            isGoneWithoutAnswer = false
            // Without a fade, which others would hear. Also if a stop is just fading out.
            if !AudioOwner.areHeadphones(new), sound?.outputs != new { sound?.gate?.close() }
            // A sound that plays also stops for headphones that join its own.
            guard let own, own != new else { return false }
            loseSound()
            return true
        }
    }

    private let hardware: any AudioHardware
    private let queue = DispatchQueue(label: "nightcue.audio", qos: .userInitiated)
    /// For the first look of a start and the look after a notice. Side by side, so that one that hangs doesn't
    /// hold up a newer one.
    private let looks = DispatchQueue(
        label: "nightcue.audio.looks", qos: .userInteractive, attributes: .concurrent)
    /// Never held during a call to the hardware, which may send a notice from inside it.
    private let state = Mutex(State())
    private let questions: Questions

    init(hardware: any AudioHardware) {
        self.hardware = hardware
        questions = Questions(hardware: hardware)
        hardware.observe { [weak self] in self?.handle($0) }
    }

    deinit {
        let (sound, tonight) = state.withLock { ($0.sound, $0.tonight) }
        guard sound != nil || tonight != nil else { return }
        sound?.gate?.stop()
        tonight?.gate?.stop()
        queue.async { [hardware] in
            hardware.halt()
            hardware.deactivate()
        }
    }

    // MARK: Who has the audio

    /// Takes the audio for a hearing check or a night, and ends the study sound first. Throws if either
    /// has it already, or if the task is cancelled before the audio is handed over.
    func claim(_ use: AudioUse) async throws -> AudioClaim {
        guard use != .study else { throw AudioRefusal.inUse }
        try Task.checkCancellation()
        announceClaim()
        return try await takeAnnouncedClaim(use)
    }

    /// The first half of `claim`: from here until the second half has had its turn, no start is heard.
    func announceClaim() {
        state.withLock { $0.announceClaim() }
    }

    /// The second half. Apart only so that a test can call a start in between.
    func takeAnnouncedClaim(_ use: AudioUse) async throws -> AudioClaim {
        let isCancelled = Flag()
        let claim = try? await withTaskCancellationHandler {
            try await run {
                let claim: AudioClaim? = self.state.withLock { state in
                    state.claimsOnTheWay -= 1
                    guard !isCancelled.isSet, state.claim == nil else { return nil }
                    state.claims += 1
                    state.claim = AudioClaim(use: use, id: state.claims)
                    return state.claim
                }
                guard let claim else {
                    // Its call has silenced the loop, whose engine still runs.
                    self.endIfOver()
                    throw AudioRefusal.inUse
                }
                // Also a loop that was started after the call: from here on the audio is taken.
                self.end()
                return claim
            }
        } onCancel: {
            isCancelled.set()
        }
        // Whoever cancelled may never look at the claim, and it would block the study sound for good.
        if Task.isCancelled {
            if let claim { await release(claim) }
            throw CancellationError()
        }
        guard let claim else { throw AudioRefusal.inUse }
        return claim
    }

    /// Gives the audio back. Starts nothing. Does nothing if the claim is no longer in force.
    func release(_ claim: AudioClaim) async {
        try? await run {
            self.state.withLock { if $0.claim?.id == claim.id { $0.claim = nil } }
        }
    }

    // MARK: The study sound

    /// Loops a signature in place of any that plays, and returns once it is being rendered. Without
    /// headphones it waits a little for them. If it throws, nothing plays. A loss, a stop or a claim from
    /// the call on makes it throw, also while it waits for its turn. So does the end of its task. It
    /// throws after `longestStart` at the latest.
    func startStudy(_ signature: SignatureID, level: DBFS) async throws {
        let ticket = takeTicket(.study)
        try await start(ticket) { try self.playStudy(signature, level: level, ticket) }
    }

    /// Runs `play` in its turn. If the task is cancelled, nothing of it stays.
    private func start(
        _ ticket: Ticket, _ play: @escaping @Sendable () throws -> Void
    ) async throws {
        do {
            guard ticket.outputs != nil else { throw AudioRefusal.tooSlow }
            try await withTaskCancellationHandler {
                // Who ends a check doesn't let its `begin` wait for iOS.
                try await run(
                    until: ticket.end, endedBy: ticket.isCheck ? ticket.isCancelled : nil, play)
            } onCancel: {
                cancel(ticket)
            }
            try Task.checkCancellation()
        } catch {
            let (isCancelled, isLate) = (Task.isCancelled, error as? AudioRefusal == .tooSlow)
            guard isCancelled || isLate else { throw error }
            // Perhaps only after the loop had begun.
            cancel(ticket)
            if isLate {
                await giveUp(ticket)
                // Whenever iOS answers.
                queue.async { self.endIfOver() }
            } else {
                let end = ContinuousClock.now + .seconds(Self.longestStop)
                try? await run(until: min(ticket.end, end)) { self.endIfOver() }
            }
            throw isCancelled ? CancellationError() : error
        }
    }

    /// Silences this start and all older ones for good, and returns once nothing of them is heard. A later one
    /// stays. Older checks are over already.
    private func giveUp(_ ticket: Ticket) async {
        let gate = state.withLock { state -> SoundGate? in
            if !ticket.isCheck { state.givenUp = max(state.givenUp, ticket.number) }
            guard let sound = state.sound, sound.ticket.isCheck == ticket.isCheck,
                sound.ticket.number <= ticket.number
            else { return nil }
            sound.gate?.stop()
            return sound.gate
        }
        guard let gate else { return }
        let end = ContinuousClock.now + .seconds(Self.longestFade)
        // Detached, because a sleep in a cancelled task doesn't wait.
        await Task.detached(priority: .high) {
            while gate.isFading, .now < end { try? await Task.sleep(for: .milliseconds(2)) }
        }.value
    }

    /// Ends this start and its loop, and no other.
    private func cancel(_ ticket: Ticket) {
        ticket.isCancelled.set()
        state.withLock { state in
            if state.sound?.ticket.isCancelled === ticket.isCancelled { state.sound?.gate?.stop() }
        }
    }

    private func playStudy(_ signature: SignatureID, level: DBFS, _ ticket: Ticket) throws {
        // Calls at the same moment may get here in another order.
        let isOvertaken = self.state.withLock { state in
            defer { state.newestTurn = max(state.newestTurn, ticket.number) }
            return ticket.number < state.newestTurn
        }
        guard self.state.withLock({ $0.claim == nil }) else { throw AudioRefusal.inUse }
        let isOver = self.state.withLock {
            isOvertaken
                || $0.isOver(
                    ticket, isWaiting: ticket.mustWait, hasSounded: false, hasStarted: false)
        }
        guard !isOver else {
            // A loop that was started later may play by now. It stays. An older one doesn't.
            if isOvertaken { self.endIfOver() } else { self.end() }
            throw AudioRefusal.cancelled
        }
        // The session stays active for the next loop.
        self.end(deactivates: false)
        do {
            try self.begin(signature, level: level, ticket)
        } catch {
            self.end()
            throw error
        }
    }

    /// Returns after `longestStop` at the latest. If iOS hangs, the clean-up follows when it answers.
    func stopStudy() async {
        let end = ContinuousClock.now + .seconds(Self.longestStop)
        cancelStudy()
        // Not a loop that was started after the call.
        try? await run(until: end) { self.endIfOver() }
    }

    /// Whether the loop of the latest start is being rendered in its headphones. Changes nothing. False if iOS
    /// doesn't tell the outputs within `longestAnswer`.
    func isStudyPlaying() async -> Bool {
        let end = ContinuousClock.now + .seconds(Self.longestAnswer)
        guard state.withLock({ $0.sound != nil }), let outputs = await questions.outputs(until: end)
        else { return false }
        return state.withLock { state in
            guard let sound = state.sound, sound.hasStarted, !state.isSoundOver,
                !sound.ticket.isCheck, sound.ticket.number == state.starts, sound.outputs == outputs
            else { return false }
            return sound.gate?.wasRendered(within: Self.longestGap) == true
        }
    }

    /// Silences the loop and cancels every start called so far, at once.
    private func cancelStudy() { state.withLock { $0.cancelStudy() } }

    private func takeTicket(_ use: AudioUse) -> Ticket {
        let end = ContinuousClock.now + .seconds(Self.longestStart)
        // Before the look, which may take a moment, so that the order is that of the calls.
        let isCancelled = Flag()
        let check = use == .hearingCheck ? endCheck(isCancelled) : nil
        let (number, stops, interruptions, first) = state.withLock { state in
            let number: Int
            if let check {
                number = check
            } else {
                state.starts += 1
                if let sound = state.sound, !sound.ticket.isCheck, !sound.hasStarted {
                    sound.gate?.stop()
                }
                number = state.starts
            }
            return (number, state.stops, state.interruptions, state.beginReading())
        }
        var reading = first
        let lookEnd = min(
            end, .now + .seconds(use == .hearingCheck ? Self.longestStop : Self.longestLook))
        /// Answers that no longer count, because a notice after them got none in time.
        var outdated: Set<AudioOutput> = []
        while true {
            let outputs = outputs(until: lookEnd)
            let (ticket, isLost) = state.withLock { state -> (Ticket?, Bool) in
                guard let outputs else {
                    let ticket = Ticket(
                        use: use, number: number, stops: stops, interruptions: interruptions,
                        losses: state.losses, outputs: nil, end: end, isCancelled: isCancelled)
                    return (ticket, false)
                }
                if reading < state.lastReading, state.outputs.isEmpty {
                    outdated.formUnion(outputs)
                    reading = state.beginReading()
                    return (nil, false)
                }
                // Counted after the look: what was gone before the call is no loss for this start. But a
                // newer look may have found already that its headphones are gone.
                let isLost = state.see(outputs, reading: reading)
                let isGone = Self.isLoss(from: outputs.union(outdated), to: state.outputs)
                let ticket = Ticket(
                    use: use, number: number, stops: stops, interruptions: interruptions,
                    losses: isGone ? state.losses - 1 : state.losses,
                    outputs: outputs, end: end, isCancelled: isCancelled)
                return (ticket, isLost)
            }
            if isLost { queue.async { [self] in goOnOrEnd() } }
            if let ticket { return ticket }
        }
    }

    /// Nil if iOS doesn't answer in time.
    private func outputs(until end: ContinuousClock.Instant) -> Set<AudioOutput>? {
        let answer = Answer()
        looks.async { [hardware] in
            answer.outputs.withLock { $0 = hardware.outputs() }
            answer.isThere.signal()
        }
        // In short pieces: the clock of a semaphore stands still while the phone sleeps.
        while true {
            let left = ContinuousClock.now.duration(to: end) / .seconds(1)
            let piece = min(max(left, 0), Self.lookInterval)
            if answer.isThere.wait(timeout: .now() + piece) == .success { break }
            guard .now < end else { return nil }
        }
        return answer.outputs.withLock { $0 }
    }

    private final class Answer: Sendable {
        let outputs = Mutex<Set<AudioOutput>?>(nil)
        let isThere = DispatchSemaphore(value: 0)
    }

    private func begin(_ signature: SignatureID, level: DBFS, _ ticket: Ticket) throws {
        // On record before the hardware is touched, so that `end` cleans up.
        state.withLock {
            $0.sound = Sound(
                signature: signature, level: level, ticket: ticket, isWaiting: ticket.mustWait,
                end: ticket.end)
        }
        try checkKnown(signature)
        var made: Samples?
        if ticket.mustWait {
            try playInHeadphonesThatCome(signature, level: level, &made)
        } else {
            try startEngine(signature, level: level, &made)
            // Activating may have moved the sound.
            try openNow()
        }
        try waitUntilRendered()
    }

    private func checkKnown(_ signature: SignatureID) throws {
        let known = SignatureCatalog.subjects + [SignatureCatalog.control]
        guard known.contains(signature) else { throw AudioRefusal.unknownSound }
    }

    /// After a loss: brings the loop to other headphones if they come in time, and otherwise ends it. Only on
    /// `queue`.
    private func goOnOrEnd() {
        guard state.withLock({ $0.move }) != nil else { return endIfOver() }
        // More than once if it is lost again just as it is let out.
        while let move = state.withLock({ $0.move }) { goOn(move) }
    }

    private func goOn(_ move: Move) {
        // The session stays active. Without a new engine soon, iOS may suspend the app on a locked phone.
        end(deactivates: false)
        let end = move.start + .seconds(Self.longestMove)
        state.withLock {
            // With the old ticket, so that whatever has happened since the start still counts.
            $0.sound = Sound(
                signature: move.signature, level: move.level, ticket: move.ticket, isWaiting: true,
                isMoving: true, end: end)
        }
        do {
            var made: Samples?
            try playInHeadphonesThatCome(move.signature, level: move.level, &made, move)
            try waitUntilRendered()
        } catch {
            if state.withLock({ $0.move }) == nil { self.end() }
        }
    }

    /// A sound, made for one sample rate.
    private typealias Samples = (rate: Double, values: [Float])

    /// Activates the session and starts an engine behind a closed gate. Makes the sound only if `made` isn't
    /// for this sample rate.
    private func startEngine(
        _ signature: SignatureID, level: DBFS, _ made: inout Samples?
    ) throws {
        try checkSound()
        let use = state.withLock { $0.sound?.ticket.use ?? .study }
        let rate: Double
        if use == .hearingCheck {
            // Our own activation may move the sound, which is no loss.
            try state.withLock { state in
                // But earbuds that went just before would be hidden by it.
                if state.isSoundOver || state.mayHaveLostOutput { throw AudioRefusal.cancelled }
                state.sound?.ticket.losses = .max
            }
        }
        do { rate = try hardware.activate(use) } catch { return try tryAgainLater(after: error) }
        if use == .hearingCheck { try settleOutputs() } else { _ = look() }
        try checkSound()
        if made?.rate != rate {
            made = SignatureCatalog.samples(for: signature, sampleRate: rate).map { (rate, $0) }
        }
        guard let made else { throw AudioRefusal.unknownSound }
        let rise = state.withLock { state -> SoundRise? in
            guard let rise = state.sound?.rise else { return nil }
            // The outputs decide, not only the source that was picked: the earbuds may still be in.
            return Self.areBuiltIn(state.sound?.settledOutputs ?? []) ? rise : rise.inHeadphones
        }
        let gate = SoundGate(
            try SoundRenderer(
                samples: made.values, sampleRate: rate, level: level, loops: true, rise: rise),
            until: state.withLock { $0.sound?.end },
            longestStandstill: use == .hearingCheck ? Self.longestStall : nil)
        // The number is on record before the start, because the engine may halt during it.
        let engine = state.withLock { state in
            state.engines += 1
            state.sound?.engine = state.engines
            state.sound?.gate = gate
            state.sound?.needsEngine = false
            return state.engines
        }
        // From here on a stop also finds the gate, so nothing that comes after this check is heard.
        try checkSound()
        do { try hardware.play(engine) { gate.render(into: $0) } } catch {
            try tryAgainLater(after: error)
        }
    }

    /// Takes the outputs that are there after our own activation as those of the check. From here on every change
    /// ends it. Throws if it may not play in them.
    private func settleOutputs() throws {
        while true {
            let (doubts, reading) = state.withLock { ($0.doubts, $0.beginReading()) }
            let answer = hardware.outputs()
            let outputs = try state.withLock { state -> Set<AudioOutput>? in
                _ = state.see(answer, reading: reading)
                if state.isSoundOver { throw AudioRefusal.cancelled }
                // The activation brings notices with it. One that still waits for its answer, or got none in time,
                // needs a newer look.
                if state.isOutdated || (state.outputs.isEmpty && state.doubts != doubts) {
                    return nil
                }
                state.sound?.ticket.losses = state.losses
                state.sound?.settledOutputs = state.outputs
                return state.outputs
            }
            guard let outputs else { continue }
            guard Self.areBuiltIn(outputs) || Self.areHeadphones(outputs) else {
                throw HearingCheckRefusal.unsuitableOutput
            }
            return
        }
    }

    /// The outputs may just be changing, so a sound that waits asks for another engine. Otherwise throws.
    private func tryAgainLater(after error: any Error) throws {
        try state.withLock { state in
            guard state.sound?.isWaiting == true else { throw error }
            state.sound?.needsEngine = true
        }
    }

    /// Waits for headphones while an engine plays digital silence, which may bring AirPods over from another
    /// device. Then lets the sound out. An engine that halts or doesn't start gets a successor. During a `move`
    /// only other headphones than the old ones count, and there is less time.
    private func playInHeadphonesThatCome(
        _ signature: SignatureID, level: DBFS, _ made: inout Samples?, _ move: Move? = nil
    ) throws {
        /// When the first engine started, and the present one.
        var start: ContinuousClock.Instant?
        var engineStart: ContinuousClock.Instant?
        /// The headphones that are there, since when, and the number of breaks then.
        var seen: (outputs: Set<AudioOutput>, since: ContinuousClock.Instant, breaks: Int)?
        while true {
            if let last = engineStart {
                let isDue = .now - last >= .seconds(Self.engineInterval)
                if isDue, state.withLock({ $0.sound?.needsEngine == true }) {
                    hardware.halt()
                    engineStart = nil
                }
            }
            if engineStart == nil {
                try startEngine(signature, level: level, &made)
                engineStart = .now
                start = start ?? engineStart
            }
            let outputs = look()
            try checkSound()
            let now = ContinuousClock.now
            let breaks = state.withLock { $0.breaks }
            if let move, now - move.start >= .seconds(Self.longestMove - Self.openingTime) {
                throw AudioRefusal.noHeadphones
            }
            if !(move?.leads(to: outputs) ?? Self.areHeadphones(outputs)) {
                seen = nil
            } else if seen?.outputs != outputs || seen?.breaks != breaks {
                seen = (outputs, now, breaks)
            }
            if let seen, let engineStart,
                now - max(seen.since, engineStart) >= .seconds(Self.steadyTime),
                open(for: seen.outputs, breaks: seen.breaks) == .done
            {
                return
            }
            guard move != nil || now - (start ?? now) < .seconds(Self.headphoneWait) else {
                throw AudioRefusal.noHeadphones
            }
            Thread.sleep(forTimeInterval: Self.lookInterval)
        }
    }

    /// Lets the sound out, if these are headphones, or the settled outputs of a check, nothing has changed since
    /// they were seen, and it isn't too late. iOS may have frozen the app in between.
    private func open(for outputs: Set<AudioOutput>, breaks: Int? = nil) -> Opening {
        state.withLock { state in
            // Nothing comes out before a look that began after the last notice.
            if state.isOutdated { return .needsNewerLook }
            guard
                state.check != nil
                    ? state.sound?.settledOutputs == outputs : Self.areHeadphones(outputs),
                state.outputs == outputs, !state.isSoundOver,
                breaks ?? state.breaks == state.breaks, let gate = state.sound?.gate,
                state.sound?.needsEngine == false, let end = state.sound?.end, .now < end
            else { return .refused }
            state.sound?.isWaiting = false
            state.sound?.ticket.losses = state.losses
            state.sound?.outputs = outputs
            gate.open()
            return .done
        }
    }

    private enum Opening { case done, refused, needsNewerLook }

    /// Lets the sound out in the outputs of now, or throws. Looks again if a notice came meanwhile and has no
    /// answer yet, or got none in time: that says nothing about whether the headphones went.
    private func openNow() throws {
        while true {
            let doubts = state.withLock { $0.doubts }
            let opening = open(for: look())
            if opening == .done { return }
            guard
                state.withLock({
                    !$0.isSoundOver && (opening == .needsNewerLook || $0.doubts != doubts)
                })
            else {
                throw AudioRefusal.cancelled
            }
        }
    }

    private func waitUntilRendered() throws {
        let end = ContinuousClock.now + .seconds(Self.longestSilence)
        while true {
            // iOS moves the sound before it says so.
            _ = look()
            try checkSound()
            let (isDone, isLate) = state.withLock { state in
                guard let latest = state.sound?.end, .now < latest else { return (false, true) }
                guard !state.isSoundOver, state.sound?.gate?.isHeard == true else {
                    return (false, false)
                }
                guard state.sound?.gate?.keep() == true else { return (false, true) }
                state.sound?.hasStarted = true
                return (true, false)
            }
            if isDone { return }
            guard !isLate, .now < end else { throw AudioRefusal.silentEngine }
            Thread.sleep(forTimeInterval: 0.005)
        }
    }

    /// Reads the outputs and takes note of them. Returns those on record then, which may be newer.
    private func look() -> Set<AudioOutput> {
        let reading = state.withLock { $0.beginReading() }
        let outputs = hardware.outputs()
        return state.withLock { state in
            _ = state.see(outputs, reading: reading)
            return state.outputs
        }
    }

    private func checkSound() throws {
        if state.withLock({ $0.isSoundOver }) { throw AudioRefusal.cancelled }
    }

    /// Whether the sound would be heard from the phone itself and nowhere else.
    private static func areBuiltIn(_ outputs: Set<AudioOutput>) -> Bool {
        !outputs.isEmpty && outputs.allSatisfy(\.isBuiltIn)
    }

    /// Whether the sound would be heard in headphones and nowhere else.
    private static func areHeadphones(_ outputs: Set<AudioOutput>) -> Bool {
        !outputs.isEmpty && outputs.allSatisfy(\.isHeadphones)
    }

    /// The outputs, with the phone's own speaker and receiver as one.
    private static func asOnePhone(_ outputs: Set<AudioOutput>) -> Set<AudioOutput> {
        Set(outputs.map { $0.isBuiltIn ? AudioOutput(type: "Speaker", id: "") : $0 })
    }

    /// Whether headphones are gone.
    private static func isLoss(from old: Set<AudioOutput>, to new: Set<AudioOutput>) -> Bool {
        old.subtracting(new).contains(where: \.isHeadphones)
    }

    // MARK: The hearing check

    /// The outputs of the last check that was answered. Nil before.
    var lastCheckedOutputs: Set<AudioOutput>? { state.withLock { $0.lastCheckedOutputs } }

    /// Plays a signature that rises, in place of a check or a study sound that plays, and returns once it is
    /// being rendered. If it throws, no check runs, unless a newer one was called.
    func startCheck(_ signature: SignatureID, level: DBFS, _ rise: SoundRise) async throws {
        let ticket = takeTicket(.hearingCheck)
        do {
            // Without the outputs it has no turn either, which would take the claim off the way again.
            if ticket.outputs != nil { try announceClaim(for: ticket) }
            try await start(ticket) {
                try self.playCheck(signature, level: level, rise, ticket)
            }
        } catch { throw reason(of: error, ticket) }
    }

    /// Announces the claim only if the check is still wanted, both in one step: a study sound that was started
    /// after a cancel must not end by a check that is over.
    private func announceClaim(for ticket: Ticket) throws {
        let isWanted = state.withLock { state in
            guard !Task.isCancelled,
                !state.isOver(ticket, isWaiting: false, hasSounded: false, hasStarted: false)
            else { return false }
            state.announceClaim()
            return true
        }
        if isWanted { return }
        // Its call has silenced the check from before.
        queue.async { self.endIfOver() }
        throw Task.isCancelled ? CancellationError() : AudioRefusal.cancelled
    }

    /// Only on `queue`.
    private func playCheck(
        _ signature: SignatureID, level: DBFS, _ rise: SoundRise, _ ticket: Ticket
    ) throws {
        state.withLock { $0.claimsOnTheWay -= 1 }
        // The check from before, or what the claim has silenced. Not a newer check.
        endIfOver()
        try checkIsWanted(ticket)
        // Also for a night that was asked for before and hasn't had its turn yet.
        guard state.withLock({ $0.claim == nil && $0.tonight == nil }) else {
            throw AudioRefusal.inUse
        }
        end()
        try checkKnown(signature)
        // Before our own session is active: what iOS says after that isn't documented.
        guard !hardware.isOtherAudioPlaying() else { throw HearingCheckError.interrupted }
        state.withLock { state in
            state.claims += 1
            state.claim = AudioClaim(use: .hearingCheck, id: state.claims)
            state.sound = Sound(
                signature: signature, level: level, rise: rise, ticket: ticket, isWaiting: false,
                end: ticket.end)
        }
        do {
            var made: Samples?
            try startEngine(signature, level: level, &made)
            try openNow()
            try waitUntilRendered()
        } catch {
            let cause = cause(of: error)
            end()
            throw cause
        }
        watchCheck(ticket)
    }

    /// What iOS refuses may only follow from something that has ended the check already, or from outputs that have
    /// changed since our own activation, perhaps without a notice so far. Only on `queue`.
    private func cause(of error: any Error) -> any Error {
        if error is HearingCheckRefusal || error as? AudioRefusal == .cancelled { return error }
        let settled = state.withLock { $0.sound?.settledOutputs }
        if settled != nil { _ = look() }
        let isOver = state.withLock {
            $0.isSoundOver || (settled != nil && $0.outputs != settled)
        }
        return isOver ? AudioRefusal.cancelled : error
    }

    private func checkIsWanted(_ ticket: Ticket) throws {
        let isOver = state.withLock {
            $0.isOver(ticket, isWaiting: false, hasSounded: false, hasStarted: false)
        }
        if isOver { throw AudioRefusal.cancelled }
    }

    /// What the contract calls it.
    private func reason(of error: any Error, _ ticket: Ticket) -> any Error {
        if error is CancellationError || error is HearingCheckError || error is HearingCheckRefusal
        {
            return error
        }
        switch error as? AudioRefusal {
        case .cancelled:
            let (isReplaced, isInterrupted) = state.withLock {
                (ticket.number < $0.checks, ticket.interruptions < $0.interruptions)
            }
            if isReplaced { return HearingCheckError.notRunning }
            // An engine that iOS halts belongs here too: it does so when the outputs change.
            return isInterrupted
                ? HearingCheckError.interrupted : HearingCheckRefusal.outputsChanged
        case .some: return error
        case nil where error as? PhoneAudioError == .noOutput:
            return HearingCheckRefusal.unsuitableOutput
        // iOS refuses the audio during a call, also one that it hasn't reported.
        case nil: return HearingCheckError.interrupted
        }
    }

    /// Looks again and again for what iOS doesn't report, until the check is gone.
    private func watchCheck(_ ticket: Ticket) {
        queue.asyncAfter(deadline: .now() + Self.checkInterval) { [weak self] in
            guard let self, isOnRecord(ticket) else { return }
            let isDisturbed = hardware.isOtherAudioPlaying()
            state.withLock { state in
                guard let gate = state.check?.gate else { return }
                if isDisturbed || gate.hasRunOut || gate.hasStoodStill
                    || !gate.wasRendered(within: Self.longestStall)
                {
                    state.loseSound()
                }
            }
            // A slow clean-up here would hold up the answer, and the level with it.
            if state.withLock({ $0.sound?.isBeingAnswered != true }) { endIfOver() }
            watchCheck(ticket)
        }
    }

    private func isOnRecord(_ ticket: Ticket) -> Bool {
        state.withLock { $0.sound?.ticket.isCancelled === ticket.isCancelled }
    }

    /// Ends the check and returns the gain that was rendered last. Throws `.notRunning` if somebody may not have
    /// heard just that: then the check ends too.
    func answerCheck() async throws -> DBFS {
        let tap = ContinuousClock.now
        // Silent first, so that the level can't rise while iOS answers.
        let (isThere, answered, changes, reading) = state.withLock {
            state -> (Bool, Sound?, Int, Int) in
            let (changes, reading) = (state.changes, state.readings)
            guard let check = state.check, check.hasStarted || state.isSoundOver else {
                return (false, nil, changes, reading)
            }
            let isHeard =
                !state.isSoundOver && check.gate?.hasRunOut == false
                && check.gate?.hasStoodStill == false
                && check.gate?.wasRendered(within: Self.longestGap) == true
            state.loseSound()
            state.sound?.isBeingAnswered = true
            return (true, isHeard ? check : nil, changes, reading)
        }
        guard isThere else { throw HearingCheckError.notRunning }
        // iOS moves the sound before it says so.
        let outputs = await questions.outputs(until: tap + .seconds(Self.longestTap / 2))
        let end = tap + .seconds(Self.longestTap)
        let isDisturbed = try? await run(until: end) { self.hardware.isOtherAudioPlaying() }
        // The level is known by now, or never will be. However long this takes doesn't change that.
        try? await run(until: end) { self.endIfOver() }
        guard let answered, let gate = answered.gate, let outputs, answered.outputs == outputs,
            isDisturbed == false
        else { throw HearingCheckError.notRunning }
        state.withLock {
            $0.lastCheckedOutputs = outputs
            // As they were at the tap: a change since then needs a new check.
            $0.checkedChanges = changes
            $0.checkedReading = reading
        }
        return Levels.level(ofGain: gate.lastGain)
    }

    /// Ends the check, and every `begin` called so far. Returns after `longestStop` at the latest.
    func stopCheck() async {
        let end = ContinuousClock.now + .seconds(Self.longestStop)
        endCheck()
        // Otherwise it would wait for a study sound that waits for headphones.
        guard state.withLock({ $0.check != nil || $0.claimsOnTheWay > 0 }) else { return }
        try? await run(until: end) { self.endIfOver() }
    }

    /// Silences the check, and ends every `begin` called so far, which returns at once. Returns the number for
    /// the next one, whose flag may be `next`.
    @discardableResult private func endCheck(_ next: Flag? = nil) -> Int {
        let (number, begins) = state.withLock { state in
            defer { state.begins = next.map { [$0] } ?? [] }
            state.checks += 1
            state.check?.gate?.stop()
            return (state.checks, state.begins)
        }
        for begin in begins { begin.set() }
        return number
    }

    // MARK: The night

    /// Ends the study sound, and plays the noise in the outputs of the last answered check. Returns once it is being
    /// rendered. Also ends a hearing check that runs. If it throws, no night is in progress and nothing of this one is heard
    /// later, except for `.alreadyRunning`, which changes nothing. It throws after `longestStart` at the latest.
    func startNight(noiseLevel: DBFS, ceiling: DBFS) async throws {
        try Task.checkCancellation()
        let night = Night()
        try state.withLock { state in
            guard state.tonight == nil else { throw NightAudioError.alreadyRunning }
            state.tonight = Tonight(night: night)
            state.announceClaim()
        }
        // Our turn cleans up after it.
        endCheck()
        let refusal = await refusal(until: night.end, noiseLevel, ceiling)
        do {
            try await withTaskCancellationHandler {
                // Also after a refusal, to take the claim off the way and to clean up the study sound.
                try await run(until: night.end, endedBy: night.isOver) {
                    try self.playNight(night, refusal, noiseLevel: noiseLevel, ceiling: ceiling)
                }
            } onCancel: {
                _ = silence(night)
            }
            try Task.checkCancellation()
        } catch {
            let isLate = error as? AudioRefusal == .tooSlow
            let gate = silence(night)
            if Task.isCancelled {
                let end = ContinuousClock.now + .seconds(Self.longestStop)
                try? await run(until: min(night.end, end)) { self.giveBack(night) }
                throw CancellationError()
            }
            if isLate {
                // Its block, or this one, cleans up whenever iOS answers.
                queue.async { self.giveBack(night) }
                let end = ContinuousClock.now + .seconds(Self.longestFade)
                while let gate, gate.isFading, .now < end {
                    try? await Task.sleep(for: .milliseconds(2))
                }
            }
            throw refusal ?? error
        }
    }

    /// What the contract refuses, in its order. Nil if the night may begin.
    private func refusal(
        until end: ContinuousClock.Instant, _ noiseLevel: DBFS, _ ceiling: DBFS
    ) async -> (any Error)? {
        let reading = state.withLock { $0.isCheckValid ? $0.beginReading() : nil }
        guard let reading else { return NightAudioError.hearingCheckNeeded }
        // They may have changed without a notice.
        let limit = min(end, .now + .seconds(Self.longestLook))
        guard let outputs = await questions.outputs(until: limit) else {
            return AudioRefusal.tooSlow
        }
        let isValid = state.withLock { state in
            _ = state.see(outputs, reading: reading)
            return state.isCheckValid
        }
        guard isValid else { return NightAudioError.hearingCheckNeeded }
        do {
            _ = try Levels.checked(noiseLevel)
            _ = try Levels.checked(ceiling)
            return nil
        } catch { return error }
    }

    /// Only on `queue`. If it throws, everything of this night is given back.
    private func playNight(
        _ night: Night, _ refusal: (any Error)?, noiseLevel: DBFS, ceiling: DBFS
    ) throws {
        state.withLock { $0.claimsOnTheWay -= 1 }
        // The study sound that the claim has silenced, or a check that was answered.
        endIfOver()
        do {
            if let refusal { throw refusal }
            try checkNight(night)
            guard state.withLock({ $0.claim == nil }) else { throw AudioRefusal.inUse }
            end()
            state.withLock { state in
                state.claims += 1
                state.claim = AudioClaim(use: .night, id: state.claims)
            }
            night.audio.withLock { $0.isTaken = true }
            let rate = try hardware.activate(.night)
            try settleNight(night)
            let gate = NightGate(
                try NightSound(
                    noise: PinkNoise.loop(level: noiseLevel, sampleRate: rate), sampleRate: rate,
                    ceiling: min(Levels.checked(ceiling), HearingFade.top)),
                sampleRate: rate, until: night.end, longestStandstill: Self.longestStall)
            night.audio.withLock { $0.gate = gate }
            // On record before the start, because the engine may halt during it.
            let engine = try state.withLock { state in
                guard state.tonight?.night === night else { throw AudioRefusal.cancelled }
                state.engines += 1
                state.tonight?.engine = state.engines
                state.tonight?.gate = gate
                return state.engines
            }
            try checkNight(night)
            try hardware.play(engine) { gate.render(into: $0) }
            try waitForNoise(night, gate)
        } catch {
            // Without `isOver`, or the call would hear of that first and not of the reason.
            _ = remove(night)
            giveBack(night)
            // What has ended it may be a change of the outputs.
            let isValid = state.withLock { $0.isCheckValid }
            let isCancelled = error as? AudioRefusal == .cancelled
            throw isCancelled && !isValid ? NightAudioError.hearingCheckNeeded : error
        }
    }

    /// Throws if something has ended or disturbed it.
    private func checkNight(_ night: Night) throws {
        let goesOn = state.withLock {
            $0.tonight?.night === night && $0.tonight?.isDisturbed == false && $0.isCheckValid
        }
        guard goesOn else { throw AudioRefusal.cancelled }
    }

    /// Our own activation may have moved the sound. From here on every change disturbs the night.
    private func settleNight(_ night: Night) throws {
        while true {
            try checkNight(night)
            let reading = state.withLock { $0.beginReading() }
            let outputs = hardware.outputs()
            let isSettled = try state.withLock { state in
                _ = state.see(outputs, reading: reading)
                // A notice that came with the activation still waits for its answer.
                if state.isOutdated { return false }
                guard state.isCheckValid, state.outputs == state.lastCheckedOutputs else {
                    throw NightAudioError.hearingCheckNeeded
                }
                state.tonight?.outputs = state.outputs
                state.tonight?.reading = reading
                return true
            }
            if isSettled { return }
            Thread.sleep(forTimeInterval: Self.lookInterval)
        }
    }

    /// Opens the gate, and returns once the engine has taken the noise.
    private func waitForNoise(_ night: Night, _ gate: NightGate) throws {
        let end = min(night.end, .now + .seconds(Self.longestSilence))
        var isOpen = false
        while true {
            // iOS moves the sound before it says so.
            _ = look()
            try checkNight(night)
            let isDone = try state.withLock { state in
                // Nothing comes out before a look that began after the last notice.
                guard !state.isOutdated else { return false }
                guard state.tonight?.night === night, state.tonight?.isDisturbed == false else {
                    throw AudioRefusal.cancelled
                }
                if !isOpen { gate.open() }
                isOpen = true
                guard gate.isTaken else { return false }
                // After `isTaken`: the piece that it counted may be the one that came too late.
                guard !gate.isCutOff else { throw AudioRefusal.silentEngine }
                guard gate.keep() else { throw AudioRefusal.tooSlow }
                state.tonight?.hasStarted = true
                return true
            }
            if isDone { return }
            guard .now < end else { throw AudioRefusal.silentEngine }
            Thread.sleep(forTimeInterval: 0.005)
        }
    }

    /// The same as `remove`, and a `beginNight` that still waits for this night throws at once.
    private func silence(_ night: Night) -> NightGate? {
        defer { night.isOver.set() }
        return remove(night)
    }

    /// From here on this night isn't in progress, and nothing more of it is heard than a fade. Returns what fades.
    private func remove(_ night: Night) -> NightGate? {
        state.withLock { state -> NightGate? in
            guard let tonight = state.tonight, tonight.night === night else { return nil }
            tonight.gate?.stop()
            state.tonight = nil
            return tonight.gate
        }
    }

    /// Halts the engine and gives the audio back, once. Only on `queue`, and after `remove`.
    private func giveBack(_ night: Night) {
        // Held until the engine has halted, so that the audio thread never has the last reference.
        let (isTaken, gate) = night.audio.withLock { audio in
            defer { audio = (false, nil) }
            return audio
        }
        guard isTaken else { return }
        if let gate {
            gate.stop()
            let start = ContinuousClock.now
            while gate.isFading, ContinuousClock.now - start < .seconds(Self.longestFade) {
                Thread.sleep(forTimeInterval: 0.002)
            }
        }
        hardware.halt()
        hardware.deactivate()
        state.withLock { $0.claim = nil }
    }

    /// Returns after `longestStop` at the latest. If iOS hangs, the clean-up follows when it answers.
    func endNight() async {
        let end = ContinuousClock.now + .seconds(Self.longestStop)
        guard let night = state.withLock({ $0.tonight?.night }) else { return }
        _ = silence(night)
        try? await run(until: end) { self.giveBack(night) }
    }

    /// Plays one cue, and returns once it has begun. If it throws, that cue is never heard. It throws after
    /// `longestCueStart` at the latest.
    func playCue(_ signature: SignatureID, level: DBFS) async throws {
        let end = ContinuousClock.now + .seconds(Self.longestCueStart)
        try Task.checkCancellation()
        let (night, gate, turn, level) = try state.withLock { state in
            let (tonight, gate) = try state.cueNight()
            let level = try Levels.checked(level)
            // A wrong cue takes no turn, which would end one that is on its way.
            try checkKnown(signature)
            return (tonight.night, gate, gate.sound.newTurn(), level)
        }
        guard let samples = night.samples(for: signature, sampleRate: gate.sampleRate) else {
            throw AudioRefusal.unknownSound
        }
        let renderer = try gate.sound.renderer(of: samples, level: level)
        var accepted: NightSound.Cue?
        while accepted == nil {
            accepted = try await handOver(renderer, turn: turn, to: gate, of: night, until: end)
            if accepted == nil { try? await Task.sleep(for: .milliseconds(5)) }
        }
        guard let cue = accepted else { return }
        while !cue.hasBegun {
            let isLate = .now >= end
            // False if it has begun just now.
            if Task.isCancelled || isLate, !cue.cancel() { return }
            if cue.isCancelled {
                try Task.checkCancellation()
                throw isLate ? AudioRefusal.tooSlow : .cancelled
            }
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    /// Hands the cue over if the outputs are still those of the night. Nil while a notice waits for its answer, and if the
    /// look is too old: then they have to be read again.
    private func handOver(
        _ renderer: SoundRenderer, turn: Int, to gate: NightGate, of night: Night,
        until end: ContinuousClock.Instant
    ) async throws -> NightSound.Cue? {
        // iOS moves the sound before it says so, or never says it.
        let reading = state.withLock { $0.beginReading() }
        let start = ContinuousClock.now
        let limit = min(end, start + .seconds(Self.longestLook))
        let outputs = await questions.outputs(until: limit)
        // One step: a disturbance or the end of the night comes before it or finds the cue. The turn belongs to this gate.
        return try state.withLock { state in
            if let outputs { _ = state.see(outputs, reading: reading) }
            guard try state.cueNight().tonight.night === night, !Task.isCancelled else {
                throw AudioRefusal.cancelled
            }
            // iOS may also have frozen the app since the answer.
            let now = ContinuousClock.now
            guard outputs != nil, now < end else { throw AudioRefusal.tooSlow }
            guard now - start < .seconds(Self.longestLook) else { return nil }
            // Also one whose reading is older than ours: it may prove a change.
            guard state.openNotices.isEmpty else { return nil }
            guard let cue = gate.sound.start(renderer, turn: turn) else {
                throw AudioRefusal.cancelled
            }
            return cue
        }
    }

    /// Ends every cue that was asked for so far.
    func stopCues() { state.withLock { $0.tonight?.gate?.sound.stopCues() } }

    /// Returns the new ceiling. Also while cues are blocked.
    func lowerCeiling(byDecibels decibels: Double) throws -> DBFS {
        try state.withLock {
            try $0.startedNight().gate.sound.lowerCeiling(byDecibels: decibels)
        }
    }

    // MARK: Silence

    /// On the thread of the notice. The sound is silenced before this returns.
    private func handle(_ notice: AudioNotice) {
        switch notice {
        case .interruptionEnded: return
        case .interruptionBegan, .servicesReset:
            state.withLock {
                $0.stops += 1
                $0.interruptions += 1
                $0.sound?.hasLostItsEngine = true
                $0.loseSound()
                $0.disturbNight()
            }
        case .engineHalted(let engine):
            let isLost = state.withLock { state in
                if state.tonight?.engine == engine { state.disturbNight() }
                // Late news of an engine that was replaced or let go.
                guard let sound = state.sound, sound.engine == engine else { return false }
                if state.isSoundOver {
                    // No loss for the start that comes next. There is only no fade to wait for.
                    state.sound?.hasLostItsEngine = true
                    return false
                }
                if sound.isWaiting {
                    // iOS may halt it for the headphones that are awaited. `queue` starts a new one.
                    state.sound?.needsEngine = true
                    return false
                }
                // Not a loss for a start that waits for its turn: that one gets its own engine.
                state.sound?.hasLostItsEngine = true
                state.loseSound()
                return true
            }
            guard isLost else { return }
        case .outputsMayHaveChanged, .outputIsGone:
            let isGone = notice == .outputIsGone
            let limit = isGone ? Self.longestDoubtAfterLoss : Self.longestDoubt
            let arrival = ContinuousClock.now
            let reading = state.withLock { state in
                let reading = state.beginReading()
                state.openNotices.append((arrival, reading, isGone))
                // Whatever the readings say: it may be back before the first one.
                if isGone { state.loseTrack() }
                // iOS says this of a device that went, not of a new category. Perhaps the earbuds were taken out.
                if isGone, state.sound?.isActivating == true { state.loseSound() }
                return reading
            }
            let outputs = outputs(until: arrival + .seconds(limit))
            let isLost = state.withLock { state in
                // After the sound was lost by it, if it was.
                defer { state.openNotices.removeAll { $0.reading == reading } }
                guard let outputs else {
                    state.loseTrack()
                    // Without outputs, a newer notice has given up before this one, and nobody knows them either.
                    if isGone, reading > state.lastReading || state.outputs.isEmpty {
                        state.isGoneWithoutAnswer = true
                    }
                    return state.loseOutputs(reading: reading)
                }
                return state.see(outputs, reading: reading)
            }
            guard isLost else { return }
        }
        queue.async { [self] in goOnOrEnd() }
    }

    /// The clean-up after a stop or a loss. Only on `queue`. By its turn another loop may play, or be about to
    /// move, which `goOnOrEnd` then does.
    private func endIfOver() {
        if state.withLock({ $0.isSoundOver && $0.move == nil }) { end() }
    }

    /// Ends the sound, if there is one: fade, halt, and let go of it. Only on `queue`.
    private func end(deactivates: Bool = true) {
        // Held until the engine has halted, so that the audio thread never has the last reference.
        guard let sound = state.withLock({ $0.sound }) else { return }
        sound.gate?.stop()
        if let gate = sound.gate, !sound.hasLostItsEngine {
            let start = ContinuousClock.now
            while gate.isFading, ContinuousClock.now - start < .seconds(Self.longestFade) {
                Thread.sleep(forTimeInterval: 0.002)
            }
        }
        hardware.halt()
        if deactivates { hardware.deactivate() }
        state.withLock { state in
            if state.check != nil { state.claim = nil }
            state.sound = nil
        }
    }

    /// Runs `work` in its turn. With an `end` it throws `.tooSlow` then, and with a flag `.cancelled` once that is
    /// set. `work` still runs when it can.
    private func run<Value: Sendable>(
        until end: ContinuousClock.Instant? = nil, endedBy flag: Flag? = nil,
        _ work: @escaping @Sendable () throws -> Value
    ) async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in
            let waiting = Waiting(continuation, until: end)
            flag?.whenSet { waiting.resume(with: .failure(AudioRefusal.cancelled)) }
            queue.async { waiting.resume(with: Result { try work() }) }
        }
    }

    /// A call that waits for its result or for its limit, whichever comes first. Then it throws `.tooSlow`.
    private final class Waiting<Value: Sendable>: Sendable {
        private let continuation: Mutex<CheckedContinuation<Value, any Error>?>
        private let limit = Mutex<Task<Void, any Error>?>(nil)

        init(
            _ continuation: CheckedContinuation<Value, any Error>,
            until end: ContinuousClock.Instant?
        ) {
            self.continuation = Mutex(continuation)
            guard let end else { return }
            // Not a dispatch timer: its clock stands still while the phone sleeps.
            let task = Task.detached(priority: .high) { [self] in
                try await Task.sleep(until: end, clock: .continuous)
                resume(with: .failure(AudioRefusal.tooSlow))
            }
            limit.withLock { $0 = task }
        }

        var isDone: Bool { continuation.withLock { $0 == nil } }

        func resume(with result: Result<Value, any Error>) {
            continuation.withLock { continuation in
                defer { continuation = nil }
                return continuation
            }?.resume(with: result)
            limit.withLock { limit in
                limit?.cancel()
                limit = nil
            }
        }
    }

    /// Looks at the outputs for whoever only asks. One look at a time serves all who asked before it began, so
    /// that a hanging iOS costs one thread, however often somebody asks.
    private final class Questions: Sendable {
        private struct State {
            /// Those who asked since the last look began.
            var waiting: [Waiting<Set<AudioOutput>>] = []
            var isLooking = false
        }
        private let hardware: any AudioHardware
        private let queue = DispatchQueue(label: "nightcue.audio.questions", qos: .userInitiated)
        private let state = Mutex(State())

        init(hardware: any AudioHardware) { self.hardware = hardware }

        /// Nil if iOS doesn't answer in time.
        func outputs(until end: ContinuousClock.Instant) async -> Set<AudioOutput>? {
            try? await withCheckedThrowingContinuation { continuation in
                let question = Waiting(continuation, until: end)
                let isFirst = state.withLock { state in
                    // Without those that have given up, or they would pile up.
                    state.waiting.removeAll(where: \.isDone)
                    state.waiting.append(question)
                    defer { state.isLooking = true }
                    return !state.isLooking
                }
                if isFirst { queue.async { self.look() } }
            }
        }

        private func look() {
            while true {
                let asked = state.withLock { state in
                    defer { state.waiting = [] }
                    state.isLooking = !state.waiting.isEmpty
                    return state.waiting
                }
                if asked.isEmpty { return }
                let outputs = hardware.outputs()
                for question in asked { question.resume(with: .success(outputs)) }
            }
        }
    }
}

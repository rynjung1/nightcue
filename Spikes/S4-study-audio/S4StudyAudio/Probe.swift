import Foundation
import NightcueCore
import Synchronization

/// How far a start goes.
enum Mode: String, Sendable, CaseIterable {
    case activation = "activation only"
    case silence = "activation with silence"
    case sound = "with the sound"
    case lowerA = "lower, way A"
    case lowerB = "lower, way B"

    var hasSound: Bool { self != .activation && self != .silence }
    /// One pass a minute, with other apps lowered during it, instead of a loop.
    var lowers: Bool { self == .lowerA || self == .lowerB }
}

/// Starts and ends one run at a time, and records what the phone says meanwhile.
///
/// The sound is heard only while the outputs hold none of the phone's own. Whatever ends a run silences it
/// on its own thread, at once and for good. The hardware follows on `queue`.
final class Probe: Sendable {
    typealias Outputs = Set<AudioOutput>

    /// How long a start waits for headphones, and how long a silent run lasts, in seconds.
    static let patience = 15.0
    static let longest = 600.0
    static let samples = [0.5, 1, 3, 10]
    /// The same headphones must have been there for so long before the sound goes on: a switch to them may
    /// still halt the engine.
    static let steady = 0.5
    /// How often a silent run gets a new engine, and how long after a halt or a failure.
    static let restarts = 5
    static let restartDelay = 0.3
    /// How long the muted engine runs on after a change of outputs, so that its own notice is recorded.
    static let linger = 1.0
    /// From the start of one pass to the start of the next, and how long one may be, in seconds.
    static let passInterval = 60.0
    static let longestPass = 12.0
    /// How long after our own change of the session the same headphones may be missing (way B), and a halted
    /// engine is taken for its result.
    static let returnTime = 2.0
    /// How long the music may be low before the pass begins.
    static let longestLowering = 10.0

    #if DEBUG
    static let build = "Debug"
    #else
    static let build = "Release"
    #endif

    struct Ended: Error {}
    /// The session was activated, but the engine didn't start.
    private struct NoEngine: Error {}

    private enum Phase {
        /// The music is as loud as ever.
        case quiet
        /// It is lowered, and the pass must begin by then.
        case lowered(Double)
        /// Until the time by which the pass must be over.
        case passing(Double)
    }

    private struct Run {
        let id: Int
        let mode: Mode
        let level: DBFS
        let start: Double
        let voice: Voice
        /// What the session granted.
        var rate: Double?
        /// Made for the sample rate of the present engine. Nil until it is ready.
        var sound: Sound?
        /// The number of the present engine: how many have halted or failed while the run was silent.
        var engine = 0
        /// Whether that engine was started and hasn't halted. Before that a halt is an older engine's.
        var hasEngine = false
        var engineSince = 0.0
        /// When the next engine is due.
        var restartsAt: Double?
        /// The headphones that are there now, and since when.
        var seen: (outputs: Outputs, since: Double)?
        /// Where the sound is heard. Nil while it isn't.
        var outputs: Outputs?
        var isOver = false
        var fades = false
        /// When the muted engine is halted, if not at once.
        var lingersUntil: Double?
        var samplesTaken = 0

        // Only for the ways that lower the music.
        var phase = Phase.quiet
        /// When the music is lowered for the next pass.
        var nextPass = 0.0
        var passes = 0
        var passStart: Double?
        var passEnd: Double?
        /// While way B has switched the session and the headphones may be missing: until when.
        var returnsBy: Double?
        /// When we last changed the session. Nil if we never did.
        var changedAt: Double?
        /// When other outputs were last seen after such a change.
        var awayAt = -Double.infinity

        /// Whether a halted engine may be the result of our own change, and nothing sounds.
        func mayHaltByChange(at time: Double) -> Bool {
            if case .passing = phase { return false }
            return outputs != nil && changedAt.map { time - $0 < Probe.returnTime } == true
        }

        /// Returns whether these headphones are new.
        mutating func see(_ outputs: Outputs, at time: Double) -> Bool {
            guard Probe.areHeadphones(outputs) else {
                seen = nil
                return false
            }
            guard seen?.outputs != outputs else { return false }
            seen = (outputs, time)
            return true
        }
    }

    private struct State {
        var run: Run?
        var count = 0
        /// Grows with every notice about outputs.
        var changes = 0
        /// Whether the session was activated and not yet deactivated.
        var isActive = false
    }

    private let hardware: any AudioHardware
    private let session: any MusicSession
    private let now: @Sendable () -> Double
    private let makeSound: @Sendable (Double, DBFS) throws -> Sound
    /// The buffer and the sample rate that iOS granted.
    private let grants: @Sendable () -> String
    /// Seconds since the start, and what happened. Must return soon.
    private let record: @Sendable (Double, String) -> Void
    private let ticks: Bool
    private let queue = DispatchQueue(label: "s4.audio", qos: .userInitiated)
    /// Never held during a call to the hardware.
    private let state = Mutex(State())

    /// Touches no audio.
    init(
        hardware: any AudioHardware, session: any MusicSession,
        now: @escaping @Sendable () -> Double,
        ticks: Bool = true,
        makeSound: @escaping @Sendable (Double, DBFS) throws -> Sound = Probe.signature,
        grants: @escaping @Sendable () -> String = { "" },
        record: @escaping @Sendable (Double, String) -> Void
    ) {
        self.hardware = hardware
        self.session = session
        self.now = now
        self.ticks = ticks
        self.makeSound = makeSound
        self.grants = grants
        self.record = record
        hardware.observe { [weak self] in self?.handle($0) }
    }

    /// Always the same one.
    static func signature(sampleRate: Double, level: DBFS) throws -> Sound {
        let samples = SignatureCatalog.subjects.first.flatMap {
            SignatureCatalog.samples(for: $0, sampleRate: sampleRate)
        }
        guard let samples else { throw Ended() }
        // One that doesn't loop would end after 5 s.
        let renderer = try SoundRenderer(
            samples: samples, sampleRate: sampleRate, level: level, loops: true)
        return Sound(
            renderer: renderer, frames: min(samples.count, Int(longestPass * sampleRate)))
    }

    // MARK: From outside

    /// In place of any run that goes on. Returns once the sound is ready, though maybe not yet heard.
    func start(_ mode: Mode, level: DBFS, from origin: String) async throws {
        let time = now()
        let voice = Voice(end: time + Self.longest, now: now)
        let id = state.withLock { state in
            state.run?.voice.mute()
            state.count += 1
            state.run = Run(
                id: state.count, mode: mode, level: level, start: time, voice: voice)
            return state.count
        }
        let loudness = mode.hasSound ? ", \(Int(level.value)) dBFS" : ""
        record(0, "START \(mode.rawValue)\(loudness), from \(origin), \(Self.build) build")
        let rate: Double? = try await onQueue {
            // First, so that a run that is over by now has its samples too.
            if self.ticks { self.tickLater(id) }
            // What an earlier run left, with the music low perhaps.
            self.switchOff()
            do { return try self.begin(id, mode, voice) } catch is NoEngine {
                self.handleHalt(id, "first engine failed", engine: 0)
                return nil
            } catch {
                // A refused activation is an answer, and isn't tried again.
                self.end(id, "didn't start")
                throw error
            }
        }
        guard mode.hasSound, let rate else { return }
        try prepare(id, engine: 0, rate: rate, level: level)
        await settle()
    }

    /// Makes the sound for one engine, and opens it as soon as that is allowed. Not on the queue: it takes a
    /// while, and the silence plays meanwhile.
    private func prepare(_ id: Int, engine: Int, rate: Double, level: DBFS) throws {
        do {
            let sound = try makeSound(rate, level)
            state.withLock {
                // A newer engine may have another rate.
                if $0.run?.id == id, $0.run?.engine == engine { $0.run?.sound = sound }
            }
        } catch {
            // For an engine that has halted meanwhile it doesn't matter.
            if end(id, "the sound can't be made", ifEngine: engine) { throw error }
        }
        queue.async { [self] in openIfAllowed() }
    }

    func stop() async {
        if let id = state.withLock({ $0.run?.id }) { end(id, "stopped", fades: true) }
        await settle()
    }

    /// Returns once everything that was queued before has run.
    func settle() async { try? await onQueue {} }

    /// Something that happened outside, for the record.
    func note(_ text: String) {
        guard let time = elapsed else { return }
        record(time, text)
    }

    private var elapsed: Double? {
        let time = now()
        return state.withLock { $0.run.map { time - $0.start } }
    }

    // MARK: On the queue

    private func begin(_ id: Int, _ mode: Mode, _ voice: Voice) throws -> Double {
        // Whatever an earlier run or engine left.
        state.withLock { if $0.run?.id == id { $0.run?.hasEngine = false } }
        hardware.halt()
        guard isGoingOn(id) else { throw Ended() }
        note("before activation: \(Self.types(hardware.outputs()))")
        let rate: Double
        state.withLock { $0.isActive = true }
        do { rate = try hardware.activate(.study) } catch {
            note("activation failed, code \((error as NSError).code)")
            throw error
        }
        state.withLock { if $0.run?.id == id { $0.run?.rate = rate } }
        note("after activation: \(Self.types(hardware.outputs()))\(grants())")
        guard isGoingOn(id) else { throw Ended() }
        guard mode != .activation else { return rate }
        do { try startEngine(id, voice) } catch {
            note("engine failed, code \((error as NSError).code)")
            throw NoEngine()
        }
        note("engine started")
        guard isGoingOn(id) else { throw Ended() }
        return rate
    }

    private func startEngine(_ id: Int, _ voice: Voice) throws {
        // On record from before the start, because it may halt during that.
        state.withLock { if $0.run?.id == id { $0.run?.hasEngine = true } }
        try hardware.play(0) { voice.render(into: $0) }
        let time = now()
        state.withLock { if $0.run?.id == id { $0.run?.engineSince = time } }
    }

    /// In place of an engine that halted or failed while the run was silent. The voice stays closed until
    /// `openIfAllowed` finds headphones.
    private func restart(_ run: Run) {
        state.withLock { if $0.run?.id == run.id { $0.run?.restartsAt = nil } }
        let rate: Double
        do { rate = try begin(run.id, run.mode, run.voice) } catch {
            return handleHalt(run.id, "engine \(run.engine) failed", engine: run.engine)
        }
        guard run.mode.hasSound else { return }
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            try? prepare(run.id, engine: run.engine, rate: rate, level: run.level)
        }
    }

    private func isGoingOn(_ id: Int) -> Bool {
        let time = now()
        return state.withLock {
            guard let run = $0.run, run.id == id, !run.isOver else { return false }
            return time - run.start < Self.longest
        }
    }

    /// For tests: whether a sound waits for its turn.
    var isSoundReady: Bool { state.withLock { $0.run?.sound != nil } }

    private func openIfAllowed() {
        let changes = state.withLock { $0.changes }
        let outputs = hardware.outputs()
        let time = now()
        let (id, isNew) = state.withLock { state -> (Int?, Bool) in
            // A notice since the look means another look.
            guard let run = state.run, !run.isOver, run.outputs == nil, state.changes == changes
            else { return (nil, false) }
            let isNew = state.run?.see(outputs, at: time) == true
            guard let seen = state.run?.seen,
                time - max(seen.since, run.engineSince) >= Self.steady,
                time - run.start < Self.patience, let sound = run.sound
            else { return (nil, isNew) }
            state.run?.outputs = outputs
            // Otherwise the first pass comes with the next tick.
            if run.mode.lowers {
                state.run?.nextPass = time
            } else {
                run.voice.open(sound, once: false)
            }
            return (run.id, isNew)
        }
        if isNew { note("headphones there, \(Self.types(outputs))") }
        guard let id else { return }
        // iOS moves the sound before it says so.
        guard hardware.outputs() == outputs else {
            end(id, "outputs changed", lingers: true)
            return
        }
        let isLowering = state.withLock { $0.run?.mode.lowers == true }
        note("\(isLowering ? "headphones steady" : "sound on"), \(Self.types(outputs))")
    }

    private func tickLater(_ id: Int) {
        queue.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self, state.withLock({ $0.run?.id == id }) else { return }
            tick()
            let goesOn = state.withLock { state in
                guard let run = state.run, run.id == id else { return false }
                return !run.isOver || run.lingersUntil != nil
                    || run.samplesTaken < Self.samples.count
            }
            if goesOn { tickLater(id) }
        }
    }

    /// On the queue, unless a test calls it while nothing else goes on.
    ///
    /// Takes the samples that are due, looks after the headphones, and ends what has lasted long enough.
    func tick() {
        let time = now()
        guard let run = state.withLock({ $0.run }) else { return }
        let elapsed = time - run.start
        let outputs = hardware.outputs()
        let due = Self.samples.filter { $0 <= elapsed }.count
        if due > run.samplesTaken {
            state.withLock { if $0.run?.id == run.id { $0.run?.samplesTaken = due } }
            let asks = time - run.voice.askedAt < 1 ? "asks for sound" : "asks for nothing"
            let found = "\(Self.types(outputs)), engine \(asks)\(grants())"
            for sample in Self.samples[run.samplesTaken..<due] {
                record(elapsed, "at \(sample) s\(elapsed - sample > 0.3 ? ", LATE" : ""): \(found)")
            }
        }
        guard !run.isOver else {
            if let end = run.lingersUntil, time >= end { finish(run.id) }
            return
        }
        if elapsed >= Self.longest {
            end(run.id, "10 minutes")
        } else if run.outputs != nil, run.mode.lowers {
            continuePasses(run, outputs)
        } else if let own = run.outputs {
            if own != outputs { end(run.id, "outputs changed", lingers: true) }
        } else if elapsed >= Self.patience {
            end(run.id, run.mode.hasSound ? "no headphones" : "done")
        } else {
            if let due = run.restartsAt, time >= due { restart(run) }
            openIfAllowed()
        }
    }

    /// As the timer does it, for tests.
    func tickOnQueue() async { try? await onQueue { self.tick() } }

    /// Only for the present run: a newer one has halted this one already.
    private func finish(_ id: Int) {
        guard let run = state.withLock({ $0.run }), run.id == id else { return }
        if run.fades {
            let start = ContinuousClock.now
            while !run.voice.isSilent, ContinuousClock.now - start < .milliseconds(100) {
                Thread.sleep(forTimeInterval: 0.002)
            }
            let time = Int((ContinuousClock.now - start) / .milliseconds(1))
            note(run.voice.isSilent ? "faded, \(time) ms" : "no fade within \(time) ms")
        }
        state.withLock { if $0.run?.id == id { $0.run?.lingersUntil = nil } }
        switchOff()
        note("halted and deactivated")
    }

    // MARK: Passes with the music lowered

    /// Called with every tick once the headphones are steady.
    private func continuePasses(_ run: Run, _ outputs: Outputs) {
        let time = now()
        if let end = run.returnsBy, time >= end {
            // From here on a notice about outputs counts again.
            state.withLock { if $0.run?.id == run.id { $0.run?.returnsBy = nil } }
        }
        let isAway = run.outputs != outputs
        if isAway {
            guard time < run.returnsBy ?? 0 else {
                end(run.id, "outputs changed", lingers: true)
                return
            }
            state.withLock { if $0.run?.id == run.id { $0.run?.awayAt = time } }
        }
        if case .lowered(let deadline) = run.phase, time >= deadline {
            end(run.id, "the pass didn't begin")
            return
        }
        if let due = run.restartsAt {
            if time >= due { restartBetweenPasses(run) }
            return
        }
        guard !isAway else { return }
        switch run.phase {
        case .quiet:
            guard time >= run.nextPass, run.sound != nil else { return }
            // Before the change: from here on the music may be low.
            setPhase(.lowered(time + Self.longestLowering), run.id)
            _ = change(run, ducks: true)
        case .lowered: openPass(run.id)
        case .passing(let deadline):
            if run.voice.isSilent {
                finishPass(run, at: time)
            } else if time >= deadline {
                end(run.id, "the pass didn't end")
            }
        }
    }

    private func setPhase(_ phase: Phase, _ id: Int) {
        state.withLock { if $0.run?.id == id { $0.run?.phase = phase } }
    }

    /// Opens the voice for one pass, if the sound still goes to the same headphones, and nothing has changed
    /// for a moment: a halt that our change brings must come before the pass. Otherwise a later tick tries
    /// again or ends the run.
    private func openPass(_ id: Int) {
        let changes = state.withLock { $0.changes }
        let outputs = hardware.outputs()
        let time = now()
        let opened: Run? = state.withLock { state in
            guard let run = state.run, run.id == id, !run.isOver, run.outputs == outputs,
                state.changes == changes, let sound = run.sound,
                time - max(run.engineSince, run.changedAt ?? 0, run.awayAt) >= Self.steady
            else { return nil }
            state.run?.returnsBy = nil
            state.run?.sound = nil
            state.run?.passes += 1
            state.run?.passStart = time
            state.run?.nextPass = time + Self.passInterval - Self.steady
            state.run?.phase = .passing(time + Self.longestPass + 1)
            run.voice.open(sound, once: true)
            return run
        }
        guard let opened else { return }
        // iOS moves the sound before it says so.
        guard hardware.outputs() == outputs else {
            end(id, "outputs changed", lingers: true)
            return
        }
        var text = "PASS \(opened.passes + 1), \(Self.types(outputs))"
        if let start = opened.passStart, let end = opened.passEnd {
            text +=
                ", \(Self.seconds(time - start)) after the last began, gap \(Self.seconds(time - end))"
        }
        note(text)
    }

    private func finishPass(_ run: Run, at time: Double) {
        state.withLock { if $0.run?.id == run.id { $0.run?.passEnd = time } }
        note("pass over")
        // Before the change: a halt by it finds no pass.
        setPhase(.quiet, run.id)
        guard change(run, ducks: false) else { return }
        guard let rate = state.withLock({ $0.run?.rate }) else { return }
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            try? prepare(run.id, engine: run.engine, rate: rate, level: run.level)
        }
    }

    /// Lowers the music or gives it back, in the way of this run. If that fails the run ends, which
    /// deactivates the session. Returns whether the run goes on.
    private func change(_ run: Run, ducks: Bool) -> Bool {
        noteOwnChange(run)
        do {
            if run.mode == .lowerA {
                try switchSession(run, ducks: ducks)
            } else {
                state.withLock { if $0.run?.id == run.id { $0.run?.hasEngine = false } }
                hardware.halt()
                try switchSession(run, ducks: ducks)
                noteOwnChange(run)
                do { try timed("engine") { try startEngine(run.id, run.voice) } } catch {
                    // If it has halted meanwhile, a new one is due already.
                    let isPresent = state.withLock { $0.run?.engine == run.engine }
                    if isPresent { throw error }
                }
            }
        } catch is Ended {
            // Does nothing if the run was ended by something else.
            end(run.id, "10 minutes")
        } catch {
            end(run.id, ducks ? "the music can't be lowered" : "the music can't be given back")
        }
        noteOwnChange(run)
        return isGoingOn(run.id)
    }

    /// Called before and after a change and before each engine start, because all of them may take a while.
    private func noteOwnChange(_ run: Run) {
        let time = now()
        state.withLock {
            guard $0.run?.id == run.id else { return }
            $0.run?.changedAt = time
            // The switch itself may take the headphones away for a moment.
            if run.mode == .lowerB { $0.run?.returnsBy = time + Self.returnTime }
        }
    }

    /// Way B needs an engine that is halted.
    private func switchSession(_ run: Run, ducks: Bool) throws {
        let option = ducks ? "duckOthers on" : "duckOthers off"
        guard run.mode == .lowerB else {
            return try timed(option) { try session.setDucking(ducks) }
        }
        // If this fails, the activation shows what it means.
        try? timed("deactivation") { try session.setActive(false) }
        guard isGoingOn(run.id) else { throw Ended() }
        try timed(option) { try session.setDucking(ducks) }
        // A call may have come meanwhile.
        guard isGoingOn(run.id) else { throw Ended() }
        try timed("activation") { try session.setActive(true) }
        guard isGoingOn(run.id) else { throw Ended() }
    }

    /// In place of an engine that our own change halted. The session is switched first, so that the new engine
    /// isn't halted by that again. `PhoneAudio` learns the new rate only from its own activation, which never
    /// lowers the music.
    private func restartBetweenPasses(_ run: Run) {
        state.withLock {
            guard $0.run?.id == run.id else { return }
            $0.run?.restartsAt = nil
            $0.run?.hasEngine = false
        }
        hardware.halt()
        noteOwnChange(run)
        do {
            // A call or a stop may have come meanwhile.
            guard isGoingOn(run.id) else { throw Ended() }
            let rate = try activateAgain()
            guard isGoingOn(run.id) else { throw Ended() }
            state.withLock { if $0.run?.id == run.id { $0.run?.rate = rate } }
            if case .lowered = run.phase { try switchSession(run, ducks: true) }
            noteOwnChange(run)
            do { try timed("engine") { try startEngine(run.id, run.voice) } } catch {
                handleHalt(run.id, "engine \(run.engine) failed", engine: run.engine)
                return
            }
            noteOwnChange(run)
            DispatchQueue.global(qos: .userInitiated).async { [self] in
                try? prepare(run.id, engine: run.engine, rate: rate, level: run.level)
            }
        } catch is Ended {
            end(run.id, "10 minutes")
        } catch {
            end(run.id, "the session can't be activated again")
        }
    }

    private func activateAgain() throws -> Double {
        var rate = 0.0
        try timed("activation for a new engine") { rate = try hardware.activate(.study) }
        note("new engine for: \(Self.types(hardware.outputs()))\(grants())")
        return rate
    }

    private func timed(_ what: String, _ work: () throws -> Void) throws {
        let start = ContinuousClock.now
        let result = Result { try work() }
        let time = Int((ContinuousClock.now - start) / .milliseconds(1))
        switch result {
        case .success: note("\(what): done, \(time) ms")
        case .failure(let error):
            note("\(what): FAILED, code \((error as NSError).code), \(time) ms")
            throw error
        }
    }

    /// Halts and deactivates, which also gives the music back. Does nothing if nothing was activated.
    private func switchOff() {
        hardware.halt()
        let wasActive = state.withLock { state in
            defer { state.isActive = false }
            return state.isActive
        }
        guard wasActive else { return }
        do { try timed("deactivation") { try session.setActive(false) } } catch {
            // The music must not stay low.
            try? timed("duckOthers off") { try session.setDucking(false) }
            try? timed("deactivation again") { try session.setActive(false) }
        }
        hardware.deactivate()
    }

    private static func seconds(_ time: Double) -> String {
        String(format: "%.1f s", locale: Locale(identifier: "en_US_POSIX"), time)
    }

    // MARK: Silence, on any thread

    /// With `lingers` the engine is halted a little later, by `tick`. The sound is silent at once anyway.
    /// With `ifEngine` only if that is still the present engine. Returns whether the run ended by this.
    @discardableResult private func end(
        _ id: Int, _ reason: String, fades: Bool = false, lingers: Bool = false,
        ifEngine engine: Int? = nil
    ) -> Bool {
        let time = now()
        let (isNew, isDue) = state.withLock { state -> (Bool, Bool) in
            guard let run = state.run, run.id == id, engine == nil || engine == run.engine
            else { return (false, false) }
            guard !run.isOver else {
                // A loss during the fade of a stop.
                if !fades { run.voice.mute() }
                // A stop, a call or a reset doesn't wait for an engine that lingers.
                guard run.lingersUntil != nil, !lingers else { return (false, false) }
                state.run?.lingersUntil = nil
                return (false, true)
            }
            if fades { run.voice.fadeOut() } else { run.voice.mute() }
            state.run?.isOver = true
            state.run?.fades = fades && run.outputs != nil
            // Without an engine there is nothing to wait for, and nothing keeps the app awake.
            let lingers = lingers && run.hasEngine
            state.run?.lingersUntil = lingers ? time + Self.linger : nil
            return (true, !lingers)
        }
        if isNew { note("END \(reason)") }
        if isDue { queue.async { [self] in finish(id) } }
        return isNew
    }

    /// A run that was never heard gets a new engine, a few times, and so does one whose engine was halted by
    /// our own change between two passes. Any other ends. Without a number it is the
    /// present engine that halted, with one it is that engine, if it is still the present one.
    private func handleHalt(_ id: Int, _ what: String, engine failed: Int? = nil) {
        enum Next { case none, end, engine(Int) }
        let time = now()
        let next = state.withLock { state -> Next in
            guard let run = state.run, run.id == id,
                failed.map({ $0 == run.engine }) ?? run.hasEngine
            else { return .none }
            state.run?.hasEngine = false
            let isWaiting = run.outputs == nil && time - run.start < Self.patience
            guard !run.isOver, isWaiting || run.mayHaltByChange(at: time),
                run.engine < Self.restarts
            else { return .end }
            state.run?.engine += 1
            state.run?.restartsAt = time + Self.restartDelay
            // It may have the wrong rate now. Without it nothing can open the voice.
            state.run?.sound = nil
            return .engine(run.engine + 1)
        }
        switch next {
        case .none: return
        case .end: end(id, what)
        case .engine(let number):
            note("\(what) while silent, new engine \(number) of \(Self.restarts)")
        }
    }

    /// On the thread of the notice. The sound is silent before this returns.
    private func handle(_ notice: AudioNotice) {
        guard let run = state.withLock({ $0.run }) else { return }
        switch notice {
        case .interruptionEnded: return
        case .interruptionBegan: end(run.id, "interruption")
        case .engineHalted: handleHalt(run.id, "engine halted")
        case .servicesReset: end(run.id, "services reset")
        case .outputsMayHaveChanged:
            let outputs = hardware.outputs()
            let time = now()
            let (own, isNew) = state.withLock { state -> (Outputs?, Bool) in
                state.changes += 1
                guard let run = state.run else { return (nil, false) }
                // Way B's own switch. The voice is closed, and opens only in the same headphones.
                if run.returnsBy != nil {
                    if run.outputs != outputs { state.run?.awayAt = time }
                    return (outputs, false)
                }
                if run.isOver || run.outputs != nil { return (run.outputs, false) }
                return (nil, state.run?.see(outputs, at: time) == true)
            }
            if isNew { note("headphones there, \(Self.types(outputs))") }
            if let own {
                if own != outputs { end(run.id, "outputs changed", lingers: true) }
            } else {
                queue.async { [self] in openIfAllowed() }
            }
        }
    }

    // MARK: Helpers

    private static func areHeadphones(_ outputs: Outputs) -> Bool {
        !outputs.isEmpty && !outputs.contains(where: \.isBuiltIn)
    }

    /// Never the name or the ID of an output.
    private static func types(_ outputs: Outputs) -> String {
        outputs.isEmpty ? "no output" : outputs.map(\.type).sorted().joined(separator: "+")
    }

    private func onQueue<Value: Sendable>(
        _ work: @escaping @Sendable () throws -> Value
    ) async throws -> Value {
        try await withCheckedThrowingContinuation { done in
            queue.async { done.resume(with: Result { try work() }) }
        }
    }
}

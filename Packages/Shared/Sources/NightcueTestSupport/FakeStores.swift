#if DEBUG

import Foundation
import NightcueCore

/// A ``SubjectStore`` that keeps subjects in memory.
public final class FakeSubjectStore: SubjectStore {
    /// A call the store received.
    public enum Call: Equatable, Sendable {
        /// A call to `all()`.
        case all
        /// A call to `save`.
        case save(Subject)
        /// A call to `delete`.
        case delete(SubjectID)
        /// A call to `deleteAll()`.
        case deleteAll
    }

    private struct State: Sendable {
        var log = CallLog<Call>()
        var subjects: [Subject] = []

        mutating func save(_ subject: Subject) {
            if let index = subjects.firstIndex(where: { $0.id == subject.id }) {
                subjects[index] = subject
            } else {
                subjects.append(subject)
            }
        }
    }

    private let state: Locked<State>

    /// Creates a store that already holds `subjects`.
    public init(subjects: [Subject] = []) {
        var initial = State()
        for subject in subjects { initial.save(subject) }
        state = Locked(initial)
    }

    /// Every call so far, oldest first, including failed ones.
    public var calls: [Call] { state.withLock { $0.log.calls } }

    /// Makes the next throwing call throw `error` and do nothing else. Calls to this add up.
    public func failNext(with error: any Error) {
        state.withLock { $0.log.failNext(with: error) }
    }

    /// Returns every subject. The contract promises no order, so this one is the reverse of the order
    /// they were first saved in, to expose callers that forget to sort.
    public func all() async throws -> [Subject] {
        try state.withLock {
            try $0.log.recordThrowing(.all)
            return $0.subjects.reversed()
        }
    }

    /// Saves a subject, replacing any with the same id.
    public func save(_ subject: Subject) async throws {
        try state.withLock {
            try $0.log.recordThrowing(.save(subject))
            $0.save(subject)
        }
    }

    /// Deletes one subject. Does nothing if the id is unknown.
    public func delete(_ id: SubjectID) async throws {
        try state.withLock {
            try $0.log.recordThrowing(.delete(id))
            $0.subjects.removeAll { $0.id == id }
        }
    }

    /// Deletes every subject.
    public func deleteAll() async throws {
        try state.withLock {
            try $0.log.recordThrowing(.deleteAll)
            $0.subjects = []
        }
    }
}

/// A ``StudySessionStore`` that keeps sessions in memory. It applies no study-session rules, such as
/// a minimum length.
public final class FakeStudySessionStore: StudySessionStore {
    /// A call the store received.
    public enum Call: Equatable, Sendable {
        /// A call to `begin`.
        case begin(app: StudyApp, mode: ListeningMode, at: Date)
        /// A call to `finish`.
        case finish(UUID, at: Date, confirmed: Bool)
        /// A call to `assign`.
        case assign(subject: SubjectID, to: UUID, confirmed: Bool)
        /// A call to `sessions`.
        case sessions(from: Date, to: Date)
        /// A call to `deleteAll()`.
        case deleteAll
    }

    private struct State: Sendable {
        var log = CallLog<Call>()
        /// In the order they began.
        var sessions: [StudySession] = []

        func index(of id: UUID) throws -> Int {
            guard let index = sessions.firstIndex(where: { $0.id == id }) else {
                throw StoreError.notFound
            }
            return index
        }
    }

    private let state: Locked<State>

    /// Creates a store that already holds `sessions`. The last one with a given id wins.
    public init(sessions: [StudySession] = []) {
        var initial = State()
        for session in sessions {
            if let index = try? initial.index(of: session.id) {
                initial.sessions[index] = session
            } else {
                initial.sessions.append(session)
            }
        }
        state = Locked(initial)
    }

    /// Every call so far, oldest first, including failed ones.
    public var calls: [Call] { state.withLock { $0.log.calls } }

    /// Makes the next throwing call throw `error` and do nothing else. Calls to this add up.
    public func failNext(with error: any Error) {
        state.withLock { $0.log.failNext(with: error) }
    }

    /// Starts a session with a new id and no subject, and returns it.
    public func begin(app: StudyApp, mode: ListeningMode, at time: Date) async throws
        -> StudySession
    {
        try state.withLock {
            try $0.log.recordThrowing(.begin(app: app, mode: mode, at: time))
            let session = StudySession(
                id: UUID(), app: app, subjectID: nil, subjectConfirmed: false, mode: mode,
                start: time, end: nil, endConfirmed: false)
            $0.sessions.append(session)
            return session
        }
    }

    /// Ends a session, or replaces its end time and whether that is confirmed. Throws
    /// `StoreError.notFound` or `StoreError.endBeforeStart`, and then changes nothing.
    public func finish(_ id: UUID, at time: Date, confirmed: Bool) async throws {
        try state.withLock {
            try $0.log.recordThrowing(.finish(id, at: time, confirmed: confirmed))
            let index = try $0.index(of: id)
            // `time >= start` would let a time through that is not a number.
            guard time.timeIntervalSince($0.sessions[index].start) >= 0 else {
                throw StoreError.endBeforeStart
            }
            $0.sessions[index].end = time
            $0.sessions[index].endConfirmed = confirmed
        }
    }

    /// Sets a session's subject and leaves its end alone. Throws `StoreError.notFound` if the session
    /// is unknown.
    public func assign(subject: SubjectID, to session: UUID, confirmed: Bool) async throws {
        try state.withLock {
            try $0.log.recordThrowing(.assign(subject: subject, to: session, confirmed: confirmed))
            let index = try $0.index(of: session)
            $0.sessions[index].subjectID = subject
            $0.sessions[index].subjectConfirmed = confirmed
        }
    }

    /// Returns the sessions that start in the range, oldest first. Sessions with the same start come
    /// back in the order they began.
    public func sessions(from: Date, to: Date) async throws -> [StudySession] {
        try state.withLock {
            try $0.log.recordThrowing(.sessions(from: from, to: to))
            return $0.sessions.enumerated()
                .filter { $0.element.start >= from && $0.element.start < to }
                .sorted { ($0.element.start, $0.offset) < ($1.element.start, $1.offset) }
                .map(\.element)
        }
    }

    /// Deletes every session.
    public func deleteAll() async throws {
        try state.withLock {
            try $0.log.recordThrowing(.deleteAll)
            $0.sessions = []
        }
    }
}

/// A ``NightLogStore`` that keeps nights in memory.
public final class FakeNightLogStore: NightLogStore {
    /// A call the store received.
    public enum Call: Sendable {
        /// A call to `save`.
        case save(NightSummary)
        /// A call to `nights`.
        case nights(last: Int)
        /// A call to `deleteAll()`.
        case deleteAll
    }

    private struct State: Sendable {
        var log = CallLog<Call>()
        var nights: [Date: NightSummary] = [:]
    }

    private let state: Locked<State>

    /// Creates a store that already holds `nights`. The last one with a given `plan.night` wins.
    public init(nights: [NightSummary] = []) {
        var initial = State()
        for night in nights { initial.nights[night.plan.night] = night }
        state = Locked(initial)
    }

    /// Every call so far, oldest first, including failed ones.
    public var calls: [Call] { state.withLock { $0.log.calls } }

    /// Makes the next throwing call throw `error` and do nothing else. Calls to this add up.
    public func failNext(with error: any Error) {
        state.withLock { $0.log.failNext(with: error) }
    }

    /// Saves a night, replacing any with the same `plan.night`.
    public func save(_ summary: NightSummary) async throws {
        try state.withLock {
            try $0.log.recordThrowing(.save(summary))
            $0.nights[summary.plan.night] = summary
        }
    }

    /// Returns the latest `count` nights, oldest first. Returns nothing if `count` is 0 or less.
    public func nights(last count: Int) async throws -> [NightSummary] {
        try state.withLock {
            try $0.log.recordThrowing(.nights(last: count))
            return $0.nights.values
                .sorted { $0.plan.night < $1.plan.night }
                .suffix(max(count, 0))
        }
    }

    /// Deletes every night.
    public func deleteAll() async throws {
        try state.withLock {
            try $0.log.recordThrowing(.deleteAll)
            $0.nights = [:]
        }
    }
}

/// A ``SelfCheckStore`` that keeps scores in memory. It stores dates as given, and doesn't move them
/// to the start of the day.
public final class FakeSelfCheckStore: SelfCheckStore {
    /// A call the store received.
    public enum Call: Equatable, Sendable {
        /// A call to `save`.
        case save(SelfCheckScore)
        /// A call to `scores`.
        case scores(from: Date, to: Date)
        /// A call to `deleteAll()`.
        case deleteAll
    }

    private struct State: Sendable {
        var log = CallLog<Call>()
        var scores: [SelfCheckScore] = []

        mutating func save(_ score: SelfCheckScore) {
            scores.removeAll { $0.subjectID == score.subjectID && $0.date == score.date }
            scores.append(score)
        }
    }

    private let state: Locked<State>

    /// Creates a store that already holds `scores`.
    public init(scores: [SelfCheckScore] = []) {
        var initial = State()
        for score in scores { initial.save(score) }
        state = Locked(initial)
    }

    /// Every call so far, oldest first, including failed ones.
    public var calls: [Call] { state.withLock { $0.log.calls } }

    /// Makes the next throwing call throw `error` and do nothing else. Calls to this add up.
    public func failNext(with error: any Error) {
        state.withLock { $0.log.failNext(with: error) }
    }

    /// Saves a score, replacing any for the same subject and date.
    public func save(_ score: SelfCheckScore) async throws {
        try state.withLock {
            try $0.log.recordThrowing(.save(score))
            $0.save(score)
        }
    }

    /// Returns the scores dated in the range, oldest first.
    public func scores(from: Date, to: Date) async throws -> [SelfCheckScore] {
        try state.withLock {
            try $0.log.recordThrowing(.scores(from: from, to: to))
            return $0.scores
                .filter { $0.date >= from && $0.date < to }
                .sorted { $0.date < $1.date }
        }
    }

    /// Deletes every score.
    public func deleteAll() async throws {
        try state.withLock {
            try $0.log.recordThrowing(.deleteAll)
            $0.scores = []
        }
    }
}

#endif

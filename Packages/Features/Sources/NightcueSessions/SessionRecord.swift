import Foundation
import NightcueCore
import SwiftData

/// A study session as it is stored. As in ``SubjectRecord``, every field is `Data`.
@Model final class SessionRecord {
    /// The bytes of the session's id, for finding.
    var id: Data
    /// The bytes of the session's start, for finding and sorting.
    var start: Data
    /// The `StudySession` in the format of ``RecordCoding``.
    var content: Data

    init(_ session: StudySession) throws {
        id = RecordCoding.bytes(of: session.id)
        start = RecordCoding.bytes(of: session.start)
        content = try RecordCoding.encode(session)
    }

    /// The start as it is stored for finding; if that can't be read, the one in the content. Without
    /// this, one damaged field would fail the reading of every range. Throws if both are damaged, as
    /// nobody can say then which day the session belongs to.
    func readableStart() throws -> Date {
        if let date = try? RecordCoding.date(from: start),
            !date.timeIntervalSinceReferenceDate.isNaN
        {
            return date
        }
        let session = try RecordCoding.decode(StudySession.self, from: content)
        // By way of the bytes, for the stand-in of a start that isn't a number.
        return try RecordCoding.date(from: RecordCoding.bytes(of: session.start))
    }
}

/// The study sessions in the store. It has no rules about studying: those are the tracker's.
struct StoredSessions: StudySessionStore {
    let file: StoreFile

    func begin(app: StudyApp, mode: ListeningMode, at time: Date) async throws -> StudySession {
        let session = StudySession(
            id: UUID(), app: app, subjectID: nil, subjectConfirmed: false, mode: mode, start: time,
            end: nil, endConfirmed: false)
        try await file.write { context in context.insert(try SessionRecord(session)) }
        return session
    }

    func finish(_ id: UUID, at time: Date, confirmed: Bool) async throws {
        try await change(id) { session, start in
            // Compared as numbers, so that an end that isn't a number is refused too. As dates it
            // would pass: for them "at or after" means "not before".
            guard time.timeIntervalSinceReferenceDate >= start.timeIntervalSinceReferenceDate
            else { throw StoreError.endBeforeStart }
            session.end = time
            session.endConfirmed = confirmed
        }
    }

    func assign(subject: SubjectID, to session: UUID, confirmed: Bool) async throws {
        try await change(session) { session, _ in
            session.subjectID = subject
            session.subjectConfirmed = confirmed
        }
    }

    func sessions(from: Date, to: Date) async throws -> [StudySession] {
        try await file.read { context in
            // All rows are read, for the reason in ``StoredNights``.
            try context.fetch(FetchDescriptor<SessionRecord>())
                .map { (start: try $0.readableStart(), content: $0.content) }
                .filter { $0.start >= from && $0.start < to }
                .sorted { $0.start < $1.start }
                .map { try RecordCoding.decode(StudySession.self, from: $0.content) }
        }
    }

    func deleteAll() async throws { try await file.deleteAll(SessionRecord.self) }

    /// Finds a session and saves it changed, in one write. If `work` throws, nothing changes.
    ///
    /// - Parameter work: Also gets the session's start as it is stored. For a start that isn't a
    ///   number that is its stand-in, as such a session could never end otherwise.
    private func change(
        _ id: UUID, _ work: @Sendable (inout StudySession, _ start: Date) throws -> Void
    ) async throws {
        let key = RecordCoding.bytes(of: id)
        try await file.write { context in
            let same = FetchDescriptor(predicate: #Predicate<SessionRecord> { $0.id == key })
            guard let record = try context.fetch(same).first else { throw StoreError.notFound }
            var session = try RecordCoding.decode(StudySession.self, from: record.content)
            try work(&session, record.readableStart())
            record.content = try RecordCoding.encode(session)
        }
    }
}

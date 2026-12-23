import Foundation
import NightcueCore
import SwiftData

/// A self-check score as it is stored. As in ``SubjectRecord``, no field is text.
@Model final class ScoreRecord {
    /// The subject checked, for finding.
    var subject: UUID
    /// The score's date, for finding and sorting.
    var date: Date
    /// The `SelfCheckScore` in the format of ``RecordCoding``.
    var content: Data

    init(_ score: SelfCheckScore) throws {
        subject = score.subjectID
        date = RecordCoding.field(score.date)
        content = try RecordCoding.encode(score)
    }
}

/// The self-check scores in the store.
struct StoredScores: SelfCheckStore {
    let file: StoreFile

    func save(_ score: SelfCheckScore) async throws {
        try await file.write { context in
            let (subject, date) = (score.subjectID, RecordCoding.field(score.date))
            let same = FetchDescriptor(
                predicate: #Predicate<ScoreRecord> { $0.subject == subject && $0.date == date })
            if let record = try context.fetch(same).first {
                record.content = try RecordCoding.encode(score)
            } else {
                context.insert(try ScoreRecord(score))
            }
        }
    }

    func scores(from: Date, to: Date) async throws -> [SelfCheckScore] {
        try await file.read { context in
            let range = FetchDescriptor(
                predicate: #Predicate<ScoreRecord> { $0.date >= from && $0.date < to },
                sortBy: [SortDescriptor(\.date)])
            return try context.fetch(range).map {
                try RecordCoding.decode(SelfCheckScore.self, from: $0.content)
            }
        }
    }

    func deleteAll() async throws { try await file.deleteAll(ScoreRecord.self) }
}

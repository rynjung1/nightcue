import Foundation
import NightcueCore
import SwiftData

/// A self-check score as it is stored. As in ``SubjectRecord``, every field is `Data`.
@Model final class ScoreRecord {
    /// The bytes of the id of the subject checked, for finding.
    var subject: Data
    /// The bytes of the score's date, for finding and sorting.
    var date: Data
    /// The `SelfCheckScore` in the format of ``RecordCoding``.
    var content: Data

    init(_ score: SelfCheckScore) throws {
        subject = RecordCoding.bytes(of: score.subjectID)
        date = RecordCoding.bytes(of: score.date)
        content = try RecordCoding.encode(score)
    }
}

/// The self-check scores in the store.
struct StoredScores: SelfCheckStore {
    let file: StoreFile

    func save(_ score: SelfCheckScore) async throws {
        try await file.write { context in
            let subject = RecordCoding.bytes(of: score.subjectID)
            let date = RecordCoding.bytes(of: score.date)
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
            // All rows are read, for the reason in ``StoredNights``.
            try context.fetch(FetchDescriptor<ScoreRecord>())
                .map { (date: try RecordCoding.date(from: $0.date), content: $0.content) }
                .filter { $0.date >= from && $0.date < to }
                .sorted { $0.date < $1.date }
                .map { try RecordCoding.decode(SelfCheckScore.self, from: $0.content) }
        }
    }

    func deleteAll() async throws { try await file.deleteAll(ScoreRecord.self) }
}

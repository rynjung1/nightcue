import Foundation
import NightcueCore
import SwiftData

/// A night as it is stored. As in ``SubjectRecord``, every field is `Data`.
@Model final class NightRecord {
    /// The bytes of the night's `plan.night`, for finding and sorting.
    var night: Data
    /// The `NightSummary` in the format of ``RecordCoding``.
    var content: Data

    init(_ summary: NightSummary) throws {
        night = RecordCoding.bytes(of: summary.plan.night)
        content = try RecordCoding.encode(summary)
    }
}

/// The nights in the store.
struct StoredNights: NightLogStore {
    let file: StoreFile

    func save(_ summary: NightSummary) async throws {
        try await file.write { context in
            let night = RecordCoding.bytes(of: summary.plan.night)
            let same = FetchDescriptor(predicate: #Predicate<NightRecord> { $0.night == night })
            if let record = try context.fetch(same).first {
                record.content = try RecordCoding.encode(summary)
            } else {
                context.insert(try NightRecord(summary))
            }
        }
    }

    func nights(last count: Int) async throws -> [NightSummary] {
        guard count > 0 else { return [] }
        return try await file.read { context in
            // A query can't sort data, and SwiftData reads whole rows even if asked for one field.
            // So all rows are read, and only the nights asked for are decoded.
            try context.fetch(FetchDescriptor<NightRecord>())
                .map { (date: try RecordCoding.date(from: $0.night), content: $0.content) }
                .sorted { $0.date < $1.date }
                .suffix(count)
                .map { try RecordCoding.decode(NightSummary.self, from: $0.content) }
        }
    }

    func deleteAll() async throws { try await file.deleteAll(NightRecord.self) }
}

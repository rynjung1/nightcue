import Foundation
import NightcueCore
import SwiftData

/// A night as it is stored. As in ``SubjectRecord``, no field is text.
@Model final class NightRecord {
    /// The night's `plan.night`, for finding and sorting.
    var night: Date
    /// The `NightSummary` in the format of ``RecordCoding``.
    var content: Data

    init(_ summary: NightSummary) throws {
        night = RecordCoding.field(summary.plan.night)
        content = try RecordCoding.encode(summary)
    }
}

/// The nights in the store.
struct StoredNights: NightLogStore {
    let file: StoreFile

    func save(_ summary: NightSummary) async throws {
        try await file.write { context in
            let night = RecordCoding.field(summary.plan.night)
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
            var latest = FetchDescriptor<NightRecord>(
                sortBy: [SortDescriptor(\.night, order: .reverse)])
            latest.fetchLimit = count
            return try context.fetch(latest).reversed().map {
                try RecordCoding.decode(NightSummary.self, from: $0.content)
            }
        }
    }

    func deleteAll() async throws { try await file.deleteAll(NightRecord.self) }
}

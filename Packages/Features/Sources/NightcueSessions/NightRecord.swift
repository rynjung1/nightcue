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

    /// The night's date as it is stored for finding; if that can't be read, the one in the content.
    func readableDate() throws -> Date {
        try RecordCoding.date(from: night) {
            try RecordCoding.decode(NightSummary.self, from: content).plan.night
        }
    }
}

/// The nights in the store.
struct StoredNights: NightLogStore {
    let file: StoreFile

    func save(_ summary: NightSummary) async throws {
        try await file.write { context in
            let night = RecordCoding.bytes(of: summary.plan.night)
            let same = FetchDescriptor(predicate: #Predicate<NightRecord> { $0.night == night })
            if let record = try context.fetch(same).first
                ?? Self.record(withDamagedDate: night, in: context)
            {
                record.content = try RecordCoding.encode(summary)
                // Only a damaged one is another.
                if record.night != night { record.night = night }
            } else {
                context.insert(try NightRecord(summary))
            }
        }
    }

    /// The night whose date can only be found in its content, as the field is damaged. Without this it
    /// would be saved a second time.
    private static func record(
        withDamagedDate night: Data, in context: ModelContext
    ) throws -> NightRecord? {
        try context.fetch(FetchDescriptor<NightRecord>()).first {
            guard RecordCoding.dateToSort(from: $0.night) == nil, let date = try? $0.readableDate()
            else { return false }
            return RecordCoding.bytes(of: date) == night
        }
    }

    func nights(last count: Int) async throws -> [NightSummary] {
        guard count > 0 else { return [] }
        return try await file.read { context in
            // A query can't sort data, and SwiftData reads whole rows even if asked for one field.
            // So all rows are read, and only the nights asked for are decoded.
            try context.fetch(FetchDescriptor<NightRecord>())
                .map { (date: try $0.readableDate(), content: $0.content) }
                .sorted { $0.date < $1.date }
                .suffix(count)
                .map { try RecordCoding.decode(NightSummary.self, from: $0.content) }
        }
    }

    func deleteAll() async throws { try await file.deleteAll(NightRecord.self) }
}

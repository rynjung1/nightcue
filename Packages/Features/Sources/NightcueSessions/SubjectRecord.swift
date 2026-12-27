import Foundation
import NightcueCore
import SwiftData

/// A subject as it is stored.
///
/// Every field of every model is `Data`: when a save fails, Core Data can write the values of the
/// row to the system log, but of data only the length.
///
/// `id` is not marked as unique. With that mark, Core Data can drop a row that breaks a rule of the
/// database without an error. ``StoreFile`` lets one write run at a time instead.
@Model final class SubjectRecord {
    /// The bytes of the subject's id, for finding.
    var id: Data
    /// The `Subject` in the format of ``RecordCoding``.
    var content: Data

    init(_ subject: Subject) throws {
        id = RecordCoding.bytes(of: subject.id)
        content = try RecordCoding.encode(subject)
    }

    func update(to subject: Subject) throws { content = try RecordCoding.encode(subject) }

    func subject() throws -> Subject { try RecordCoding.decode(Subject.self, from: content) }

    static func with(_ id: SubjectID, in context: ModelContext) throws -> SubjectRecord? {
        let key = RecordCoding.bytes(of: id)
        return try context.fetch(
            FetchDescriptor(predicate: #Predicate<SubjectRecord> { $0.id == key })
        ).first
    }
}

/// The subjects in the store.
struct StoredSubjects: SubjectStore {
    let file: StoreFile

    func all() async throws -> [Subject] {
        try await file.read { context in
            try context.fetch(FetchDescriptor<SubjectRecord>()).map { try $0.subject() }
        }
    }

    func save(_ subject: Subject) async throws {
        try await file.write { context in
            if let record = try SubjectRecord.with(subject.id, in: context) {
                try record.update(to: subject)
            } else {
                context.insert(try SubjectRecord(subject))
            }
        }
    }

    func delete(_ id: SubjectID) async throws {
        try await file.write { context in
            if let record = try SubjectRecord.with(id, in: context) { context.delete(record) }
        }
    }

    func deleteAll() async throws { try await file.deleteAll(SubjectRecord.self) }
}

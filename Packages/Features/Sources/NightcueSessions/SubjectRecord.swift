import Foundation
import NightcueCore
import SwiftData

/// A subject as it is stored.
///
/// No field is text: when two saves collide, Core Data writes the text values of the row to the
/// system log, but of data only the length.
///
/// `id` is not marked as unique. With that mark, Core Data can drop a row that breaks a rule of the
/// database without an error. ``StoreFile`` lets one write run at a time instead.
@Model final class SubjectRecord {
    var id: UUID
    /// The ``Subject`` as JSON with sorted keys.
    var content: Data

    init(_ subject: Subject) throws {
        id = subject.id
        content = try Self.encode(subject)
    }

    func update(to subject: Subject) throws { content = try Self.encode(subject) }

    func subject() throws -> Subject { try JSONDecoder().decode(Subject.self, from: content) }

    static func with(_ id: SubjectID, in context: ModelContext) throws -> SubjectRecord? {
        try context.fetch(FetchDescriptor(predicate: #Predicate<SubjectRecord> { $0.id == id }))
            .first
    }

    private static func encode(_ subject: Subject) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(subject)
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

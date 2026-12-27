import CryptoKit
import Foundation
import NightcueCore
import SwiftData

/// A night or a study session in the store that can't be read any more. It holds nothing of what is
/// in it but the date, and changes nothing by itself: see ``NightcueStores/delete(_:)``.
public struct DamagedEntry: Identifiable, Sendable {
    /// What the entry was.
    public enum Kind: String, Sendable {
        /// A study session.
        case session
        /// The record of a night.
        case night
    }

    /// Tells the entries of a store apart. Another content in the same place is another entry.
    public struct ID: Hashable, Sendable {
        /// Holds the store's own number too, so it fits no entry of another store.
        let row: PersistentIdentifier
        /// A hash of the date field and the content, to see a change. Not of a session's id field.
        let fingerprint: Data
    }

    /// What the entry was.
    public let kind: Kind
    /// The start of the session, or the night's `plan.night`. Nil if that can't be read either.
    public let date: Date?
    /// The same each time, for as long as the entry stays as it is.
    public let id: ID

    /// Nil if the content can be read.
    init?(_ record: some CheckedRecord) {
        guard !record.isReadable else { return nil }
        kind = type(of: record).kind
        date = RecordCoding.realDate(from: record.dateField)
        id = Self.id(of: record)
    }

    private static func id(of record: some CheckedRecord) -> ID {
        var hash = SHA256()
        hash.update(data: record.dateField)
        hash.update(data: record.content)
        return ID(row: record.persistentModelID, fingerprint: Data(hash.finalize()))
    }

    /// Oldest first, and those without a date last. Always the same order.
    static func isBefore(_ one: DamagedEntry, _ other: DamagedEntry) -> Bool {
        switch (one.date, other.date) {
        case (let date?, let otherDate?) where date != otherDate: date < otherDate
        case (_?, nil): true
        case (nil, _?): false
        default:
            one.kind == other.kind ? one.id.row < other.id.row : one.kind == .session
        }
    }
}

/// A record whose content can be checked, and that may be deleted alone if it is damaged.
protocol CheckedRecord: PersistentModel {
    static var kind: DamagedEntry.Kind { get }
    /// The bytes of the date, for finding and sorting.
    var dateField: Data { get }
    var content: Data { get }
    /// Whether the content can be decoded.
    var isReadable: Bool { get }
}

extension SessionRecord: CheckedRecord {
    static var kind: DamagedEntry.Kind { .session }
    var dateField: Data { start }
    var isReadable: Bool {
        (try? RecordCoding.decode(StudySession.self, from: content)) != nil
    }
}

extension NightRecord: CheckedRecord {
    static var kind: DamagedEntry.Kind { .night }
    var dateField: Data { night }
    var isReadable: Bool {
        (try? RecordCoding.decode(NightSummary.self, from: content)) != nil
    }
}

extension ModelContext {
    /// Every night and session whose content can't be decoded. Throws if one kind can't be read at all.
    func damagedEntries() throws -> [DamagedEntry] {
        func find<Record: CheckedRecord>(_ type: Record.Type) throws -> [DamagedEntry] {
            try fetch(FetchDescriptor<Record>()).compactMap { DamagedEntry($0) }
        }
        return try (find(SessionRecord.self) + find(NightRecord.self))
            .sorted(by: DamagedEntry.isBefore)
    }

    /// The row of an entry, or nil if it is gone. Throws if it isn't the same any more.
    func row(of entry: DamagedEntry) throws -> (any PersistentModel)? {
        func find<Record: CheckedRecord>(_ type: Record.Type) throws -> (any PersistentModel)? {
            // Not asked for by its number: with one of another store that could end the app.
            let all = try fetch(FetchDescriptor<Record>())
            guard let row = all.first(where: { $0.persistentModelID == entry.id.row }) else {
                return nil
            }
            guard DamagedEntry(row)?.id == entry.id else {
                throw NightcueStoresError(.entryChanged, code: 0)
            }
            return row
        }
        return switch entry.kind {
        case .session: try find(SessionRecord.self)
        case .night: try find(NightRecord.self)
        }
    }
}

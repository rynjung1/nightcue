import Foundation

/// The formats of what is in the store: the blocks of data, which are JSON with sorted keys, and the
/// bytes of a date or an id that has a field of its own.
///
/// JSON has no NaN and no infinite numbers, and `JSONEncoder` refuses them by default. Here they are
/// kept as text, so that one odd number can't cost the record of a whole night.
enum RecordCoding {
    static func encode(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        encoder.nonConformingFloatEncodingStrategy = .convertToString(
            positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return try encoder.encode(value)
    }

    static func decode<Value: Decodable>(_ type: Value.Type, from data: Data) throws -> Value {
        let decoder = JSONDecoder()
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(
            positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return try decoder.decode(type, from: data)
    }

    /// The 16 bytes of an id.
    static func bytes(of id: UUID) -> Data { withUnsafeBytes(of: id.uuid) { Data($0) } }

    /// The 8 bytes of a date. Equal dates have equal bytes. A date that isn't a number equals
    /// nothing, itself included, so it gets a stand-in. The block of data has the real one.
    static func bytes(of date: Date) -> Data {
        let seconds = date.timeIntervalSinceReferenceDate
        // Adding zero turns minus zero into zero.
        let stored = seconds.isNaN ? Date.distantPast.timeIntervalSinceReferenceDate : seconds + 0
        return withUnsafeBytes(of: stored.bitPattern.bigEndian) { Data($0) }
    }

    /// The date that ``bytes(of:)-(Date)`` made these bytes from, or its stand-in.
    static func date(from bytes: Data) throws -> Date {
        guard bytes.count == 8 else { throw CocoaError(.coderReadCorrupt) }
        let pattern = bytes.reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        return Date(timeIntervalSinceReferenceDate: Double(bitPattern: pattern))
    }

    /// The date in a field, or nil if it is damaged, isn't a number or is a stand-in.
    static func realDate(from bytes: Data) -> Date? {
        guard let date = try? date(from: bytes), date.timeIntervalSinceReferenceDate.isFinite,
            date != .distantPast
        else { return nil }
        return date
    }

    /// The date in a field, also a stand-in. Nil if the field is damaged or isn't a number.
    static func dateToSort(from field: Data) -> Date? {
        guard let date = try? date(from: field), !date.timeIntervalSinceReferenceDate.isNaN else {
            return nil
        }
        return date
    }

    /// The date in a field for finding; if that can't be read, the one that `content` gives. Without
    /// this, one damaged field would fail the reading of all. Throws if both are damaged, as nobody can
    /// say then where the entry belongs.
    static func date(from field: Data, orIn content: () throws -> Date) throws -> Date {
        if let date = dateToSort(from: field) { return date }
        // By way of the bytes, for the stand-in of a date that isn't a number.
        return try date(from: bytes(of: content()))
    }
}

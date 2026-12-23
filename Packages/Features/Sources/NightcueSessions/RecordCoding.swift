import Foundation

/// The one format of the blocks of data in the store: JSON with sorted keys.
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

    /// A date as it can be stored in a field of its own. SQLite keeps NaN as no value at all, so
    /// such a date gets a stand-in. The block of data has the real one.
    static func field(_ date: Date) -> Date {
        date.timeIntervalSinceReferenceDate.isNaN ? .distantPast : date
    }
}

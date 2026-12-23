import Foundation
import NightcueCore
import Testing

// Logged nights are replayed later, so the JSON shape of these two must not drift.

private func json(_ value: some Encodable) throws -> String {
    String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
}

@Test func signatureIsLoggedAsAPlainString() throws {
    #expect(try json(SignatureID(rawValue: "sig-03")) == #""sig-03""#)
}

@Test func levelIsLoggedWithItsValue() throws {
    #expect(try json(DBFS(value: -42.5)) == #"{"value":-42.5}"#)
}

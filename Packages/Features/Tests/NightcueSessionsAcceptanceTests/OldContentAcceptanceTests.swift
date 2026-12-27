import Foundation
import NightcueCore
import NightcueSessions
import SQLite3
import Testing

// What stands in the store since 2026-12-25, made up. Never change these texts, as such entries are on
// the iPhone. If a test here fails, the change of the type makes old entries look damaged, and the app
// would offer to delete them. Then the type has to go on reading them; a new format gets a new text.

private let fullNight = #"""
    {"cues":[{"level":{"value":-45},"pDeep":0.875,"signatureID":"sig-a",\#
    "time":800002400.25},{"level":{"value":"-inf"},"pDeep":1,"signatureID":"sig-a",\#
    "time":800002410.25}],"healthStages":[{"end":800003600.25,"stage":"awake",\#
    "start":800003000.25},{"end":800003600.25,"stage":"rem","start":800003000.25},\#
    {"end":800003600.25,"stage":"core","start":800003000.25},{"end":800003600.25,\#
    "stage":"deep","start":800003000.25},{"end":800003600.25,"stage":"unknown",\#
    "start":800003000.25}],"lightsOut":800000600.25,"plan":{"ceiling":{"value":-42.5},\#
    "controlSignature":"sig-control","cueInterval":10,"cueWindow":[900,10800],\#
    "cued":[{"signatureID":"sig-a","subjectID":"6F1D2C3B-0A49-4E58-8C67-7B6A5D4E3F21",\#
    "weight":0.5}],"isAdaptationNight":false,"maxCueTime":1800,"night":800000000.25,\#
    "uncuedControl":"0B1C2D3E-4F50-4A61-9B72-8C93A4B5C6D7"},"sleepOnset":800001200.25,\#
    "stops":["stirring","signalLost","windowEnded","capReached","routeChanged",\#
    "interrupted","userEnded"]}
    """#
private let shortNight = #"""
    {"cues":[],"healthStages":[],"lightsOut":800087000.25,"plan":{"ceiling":{"value":-42.5},\#
    "controlSignature":"sig-control","cueInterval":10,"cueWindow":[900,10800],"cued":[],\#
    "isAdaptationNight":true,"maxCueTime":1800,"night":800086400.25},"stops":[]}
    """#
private let fullSession = #"""
    {"app":"goodNotes","end":800001800.25,"endConfirmed":true,\#
    "id":"6F1D2C3B-0A49-4E58-8C67-7B6A5D4E3F21","mode":"overMusic","start":800000000.25,\#
    "subjectConfirmed":true,"subjectID":"0B1C2D3E-4F50-4A61-9B72-8C93A4B5C6D7"}
    """#
private let shortSession = #"""
    {"app":"paper","endConfirmed":false,"id":"0B1C2D3E-4F50-4A61-9B72-8C93A4B5C6D7",\#
    "mode":"alone","start":800086400.25,"subjectConfirmed":false}
    """#

private let nine = Date(timeIntervalSinceReferenceDate: 800_000_000.25)
private func makeSubject() throws -> UUID {
    try #require(UUID(uuidString: "6F1D2C3B-0A49-4E58-8C67-7B6A5D4E3F21"))
}
private func makeOther() throws -> UUID {
    try #require(UUID(uuidString: "0B1C2D3E-4F50-4A61-9B72-8C93A4B5C6D7"))
}

private func makeFullNight() throws -> NightSummary {
    let id = SignatureID(rawValue: "sig-a")
    let stages: [SleepStage] = [.awake, .rem, .core, .deep, .unknown]
    return NightSummary(
        plan: NightPlan(
            night: nine,
            cued: [SubjectWeight(subjectID: try makeSubject(), signatureID: id, weight: 0.5)],
            uncuedControl: try makeOther(), isAdaptationNight: false,
            controlSignature: SignatureID(rawValue: "sig-control"), cueWindow: 900...10_800,
            cueInterval: 10, maxCueTime: 1_800, ceiling: DBFS(value: -42.5)),
        lightsOut: nine + 600, sleepOnset: nine + 1_200,
        cues: [
            CueEvent(time: nine + 2_400, signatureID: id, level: DBFS(value: -45), pDeep: 0.875),
            CueEvent(time: nine + 2_410, signatureID: id, level: DBFS(value: -.infinity), pDeep: 1),
        ],
        stops: [
            .stirring, .signalLost, .windowEnded, .capReached, .routeChanged, .interrupted,
            .userEnded,
        ],
        healthStages: stages.map {
            SleepStageInterval(start: nine + 3_000, end: nine + 3_600, stage: $0)
        })
}

/// Everything that may be missing is missing.
private func makeShortNight() -> NightSummary {
    NightSummary(
        plan: NightPlan(
            night: nine + 86_400, cued: [], uncuedControl: nil, isAdaptationNight: true,
            controlSignature: SignatureID(rawValue: "sig-control"), cueWindow: 900...10_800,
            cueInterval: 10, maxCueTime: 1_800, ceiling: DBFS(value: -42.5)),
        lightsOut: nine + 87_000, sleepOnset: nil, cues: [], stops: [], healthStages: [])
}

private func makeSessions() throws -> [StudySession] {
    [
        StudySession(
            id: try makeSubject(), app: .goodNotes, subjectID: try makeOther(),
            subjectConfirmed: true, mode: .overMusic, start: nine, end: nine + 1_800,
            endConfirmed: true),
        StudySession(
            id: try makeOther(), app: .paper, subjectID: nil, subjectConfirmed: false,
            mode: .alone, start: nine + 86_400, end: nil, endConfirmed: false),
    ]
}

private func text(_ value: some Any) -> String {
    var text = ""
    dump(value, to: &text)
    return text
}

@Suite struct OldContentAcceptanceTests {
    /// Puts the texts in the place of two nights and two sessions, saved in the order of their dates.
    private func write(into folder: URL) async throws {
        do {
            let stores = try await NightcueStores(folder: folder)
            try await stores.nights.save(try makeFullNight())
            try await stores.nights.save(makeShortNight())
            for session in try makeSessions() {
                _ = try await stores.sessions.begin(app: .quizlet, mode: .alone, at: session.start)
            }
        }
        let file = try database(under: folder)
        try await untilClosed(file)
        var connection: OpaquePointer?
        defer { sqlite3_close(connection) }
        try #require(
            sqlite3_open_v2(file.path, &connection, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
        for (table, contents) in [
            ("ZNIGHTRECORD", [fullNight, shortNight]),
            ("ZSESSIONRECORD", [fullSession, shortSession]),
        ] {
            for (row, content) in contents.enumerated() {
                let bytes = content.utf8.map { String(format: "%02X", $0) }.joined()
                let statement = """
                    UPDATE \(table) SET ZCONTENT = X'\(bytes)' WHERE Z_PK =
                    (SELECT Z_PK FROM \(table) ORDER BY Z_PK LIMIT 1 OFFSET \(row))
                    """
                try #require(sqlite3_exec(connection, statement, nil, nil, nil) == SQLITE_OK)
                try #require(sqlite3_changes(connection) == 1)
            }
        }
    }

    @Test func whatIsOnTheIPhoneGoesOnBeingRead() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        try await write(into: folder)
        let stores = try await NightcueStores(folder: folder)
        let nights = try await stores.nights.nights(last: 5)
        #expect(text(nights) == text([try makeFullNight(), makeShortNight()]))
        let sessions = try await stores.sessions.sessions(from: nine, to: .distantFuture)
        #expect(sessions == (try makeSessions()))
        #expect(try await stores.damagedEntries().isEmpty)
    }
}

import Foundation
import NightcueCore
import NightcueTestSupport
import SwiftData
import Testing

@testable import NightcueSessions

private let nine = Date(timeIntervalSince1970: 1_700_000_000)
private let minute = 60.0

/// A full day with the real store on disk, and iOS ending the app in the middle of it.
@Suite(.timeLimit(.minutes(5))) struct TrackerDayTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private let clock = FakeClock(now: nine)
    private let player = FakeStudySoundPlayer()
    private let zero = ContinuousClock.now

    private func at(_ minutes: Double) -> Date { nine + minutes * minute }

    private func makeTracker(_ stores: NightcueStores) -> SessionTracker {
        SessionTracker(
            subjects: stores.subjects, sessions: stores.sessions, player: player, clock: clock,
            uptime: { [clock, zero] in zero + .seconds(clock.now.timeIntervalSince(nine)) },
            calendar: Calendar(identifier: .gregorian), sleep: untilCancelled)
    }

    /// Goes on until this many minutes after nine, with a check every 15 seconds.
    private func watch(_ tracker: SessionTracker, until minutes: Double) async throws {
        while clock.now < at(minutes) {
            clock.advance(by: 15)
            try await tracker.check()
        }
    }

    @Test func aFullDayIsKept() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let math = Subject(
            id: UUID(), name: "Made-up", signatureID: SignatureID(rawValue: "sig-a"), studyApps: [],
            schedule: [])

        func untilIOSEndsTheApp() async throws -> [UUID] {
            let stores = try await NightcueStores(folder: folder)
            try await stores.subjects.save(math)
            let tracker = makeTracker(stores)
            // Docs, with a break of a minute, which makes one session of both parts.
            let docs = try await tracker.start(app: .googleDocs, mode: .alone)
            #expect(player.playing == nil)
            try await tracker.confirm(subject: math.id, for: docs.id)
            #expect(player.playing == math.signatureID)
            try await watch(tracker, until: 30)
            try await tracker.stop(app: .googleDocs)
            clock.set(at(31))
            let again = try await tracker.start(app: .googleDocs, mode: .alone)
            #expect(again.id == docs.id && again.subjectID == math.id)
            try await watch(tracker, until: 50)
            try await tracker.stop(app: .googleDocs)
            #expect(player.playing == nil)
            // Quizlet, never closed; then paper, forgotten for more than 2 hours.
            clock.set(at(60))
            let cards = try await tracker.start(app: .quizlet, mode: .alone)
            try await watch(tracker, until: 80)
            let paper = try await tracker.start(app: .paper, mode: .alone)
            try await tracker.confirm(subject: math.id, for: paper.id)
            #expect(player.playing == math.signatureID)
            try await watch(tracker, until: 205)
            #expect(player.playing == nil)
            clock.set(at(210))
            let notes = try await tracker.start(app: .goodNotes, mode: .alone)
            return [docs.id, cards.id, paper.id, notes.id]
        }
        var ids = try await untilIOSEndsTheApp()
        await player.stop()
        clock.set(at(250))

        func evening() async throws {
            let tracker = try await makeTracker(NightcueStores(folder: folder))
            // On the iPad Ryan writes on, whatever happened to the app.
            let during = try await tracker.overview(from: nine, to: at(1_440))
            #expect(during.running?.id == ids[3])
            #expect(during.usable.map(\.id) == [ids[0]])
            #expect(during.needsEnd.map(\.id) == [ids[1], ids[2]])
            clock.set(at(270))
            try await tracker.stop(app: .goodNotes)
            clock.set(at(300))
            ids.append(try await tracker.start(app: .googleDocs, mode: .alone).id)
            try await watch(tracker, until: 310)
            try await tracker.settle()
            #expect(player.playing == nil)
            try await tracker.confirmEnd(of: ids[1], at: at(80))
        }
        try await evening()

        // What is on disk, read after another start of the app.
        let tracker = try await makeTracker(NightcueStores(folder: folder))
        let day = try await tracker.overview(from: nine, to: at(1_440))
        #expect(day.running == nil)
        #expect(day.usable.map(\.id) == [ids[0], ids[1], ids[3]])
        #expect(day.usable.map(\.start) == [nine, at(60), at(210)])
        #expect(day.usable.map(\.end) == [at(50), at(80), at(270)])
        #expect(day.needsEnd.map(\.id) == [ids[2], ids[4]])
        #expect(day.needsEnd.map(\.end) == [at(200), at(310)])
    }

    /// A session from ten days ago can't be decoded any more. Its week is lost, and nothing else.
    @Test func aDamagedRowBlocksOnlyItsWeek() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let day = 24 * 60.0
        let math = Subject(
            id: UUID(), name: "Made-up", signatureID: SignatureID(rawValue: "sig-a"), studyApps: [],
            schedule: [])

        func makeDamage() async throws -> [UUID] {
            let file = try await StoreFile.open(folder)
            let sessions = StoredSessions(file: file)
            try await StoredSubjects(file: file).save(math)
            let old = try await sessions.begin(app: .quizlet, mode: .alone, at: at(-20 * day))
            let broken = try await sessions.begin(app: .quizlet, mode: .alone, at: at(-10 * day))
            let good = try await sessions.begin(app: .googleDocs, mode: .alone, at: at(-3 * day))
            try await sessions.assign(subject: math.id, to: good.id, confirmed: true)
            try await sessions.finish(good.id, at: at(-3 * day + 30), confirmed: true)
            try await file.write { context in
                for record in try context.fetch(FetchDescriptor<SessionRecord>())
                where record.id == RecordCoding.bytes(of: broken.id) {
                    record.content = Data("broken".utf8)
                }
            }
            return [old.id, broken.id, good.id]
        }
        let ids = try await makeDamage()
        let stores = try await NightcueStores(folder: folder)
        let tracker = makeTracker(stores)
        let docs = try await tracker.start(app: .googleDocs, mode: .alone)
        #expect(docs.subjectID == math.id && player.playing == math.signatureID)
        try await watch(tracker, until: 30)
        try await tracker.stop(app: .googleDocs)
        try await tracker.settle()
        let today = try await tracker.overview(from: nine, to: at(day))
        #expect(today.usable.map(\.id) == [docs.id] && today.needsEnd.isEmpty)
        let old = try await stores.sessions.sessions(from: at(-21 * day), to: at(-19 * day))
        #expect(old.map(\.id) == [ids[0]] && old.first?.end == at(-20 * day))
        await #expect(throws: NightcueStoresError.self) {
            try await tracker.overview(from: at(-11 * day), to: at(day))
        }
    }

    /// Only the field for finding is damaged: the content still has the start, so nothing is lost.
    @Test func aDamagedStartFieldLosesNothing() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let notANumber = withUnsafeBytes(of: Double.nan.bitPattern.bigEndian) { Data($0) }
        let file = try await StoreFile.open(folder)
        let sessions = StoredSessions(file: file)
        func damage(_ id: UUID, _ change: @Sendable (SessionRecord) -> Void) async throws {
            try await file.write { context in
                for record in try context.fetch(FetchDescriptor<SessionRecord>())
                where record.id == RecordCoding.bytes(of: id) {
                    change(record)
                }
            }
        }
        for (number, bytes) in [Data(), Data([1, 2, 3]), notANumber].enumerated() {
            let start = at(-15_000 + Double(number))
            let old = try await sessions.begin(app: .quizlet, mode: .alone, at: start)
            try await damage(old.id) { $0.start = bytes }
            #expect(try await sessions.sessions(from: start, to: start + 1) == [old], "\(number)")
            #expect(try await sessions.sessions(from: start + 1, to: start + 2).isEmpty)
            // Its end can be saved, and is still checked against the start.
            await #expect(throws: (any Error).self) {
                try await sessions.finish(old.id, at: start - 1, confirmed: true)
            }
            let tracker = makeTracker(try await NightcueStores(folder: folder))
            try await tracker.start(app: .googleDocs, mode: .alone)
            try await tracker.settle()
            #expect(try await sessions.sessions(from: start, to: start + 1).first?.end == start)
        }
        // With the content damaged too, nobody knows the day, so every range throws.
        let lost = try await sessions.begin(app: .quizlet, mode: .alone, at: at(-20_000))
        try await damage(lost.id) { ($0.start, $0.content) = (Data(), Data()) }
        await #expect(throws: NightcueStoresError.self) {
            try await sessions.sessions(from: nine, to: at(1))
        }
    }
}

import Foundation
import NightcueCore
import NightcueSessions
import NightcueTestSupport
import Testing

private let evening = Date(timeIntervalSince1970: 1_700_000_000.25)

/// A night with one cue. The signature's name can be searched for in the files.
private func night(_ day: Int, signature: String = "sig-01") -> NightSummary {
    let start = evening + Double(day) * 86_400
    let id = SignatureID(rawValue: signature)
    return NightSummary(
        plan: NightPlan(
            night: start,
            cued: [SubjectWeight(subjectID: UUID(), signatureID: id, weight: 1)],
            uncuedControl: nil, isAdaptationNight: false,
            controlSignature: SignatureID(rawValue: "sig-control"), cueWindow: 900...10_800,
            cueInterval: 10, maxCueTime: 1_800, ceiling: DBFS(value: -42.5)),
        lightsOut: start + 600, sleepOnset: start + 1_200,
        cues: [
            CueEvent(time: start + 2_400, signatureID: id, level: DBFS(value: -45), pDeep: 0.875)
        ],
        stops: [.windowEnded], healthStages: [])
}

private func score(_ subject: SubjectID, _ value: Double) -> SelfCheckScore {
    SelfCheckScore(subjectID: subject, date: evening, score: value)
}

/// The files that hold the id, as bytes or as text.
private func files(holding id: UUID, under folder: URL) throws -> [String] {
    let bytes = withUnsafeBytes(of: id.uuid) { Data($0) }
    let raw = try files(under: folder).filter {
        try Data(contentsOf: $0).range(of: bytes) != nil
    }.map(\.lastPathComponent)
    return try raw + files(holding: id.uuidString, under: folder)
        + files(holding: id.uuidString.lowercased(), under: folder)
}

@Suite(.serialized) struct NightAndScoreAcceptanceTests {
    @Test func nightsFollowTheContract() async throws {
        let violations = await NightLogStoreConformance.run {
            try await NightcueStores(folder: newFolder()).nights
        }
        #expect(violations.isEmpty, "\(violations)")
    }

    @Test func scoresFollowTheContract() async throws {
        let violations = await SelfCheckStoreConformance.run {
            try await NightcueStores(folder: newFolder()).selfChecks
        }
        #expect(violations.isEmpty, "\(violations)")
    }

    @Test func nightsAndScoresAreThereAfterOpeningAgain() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let math = UUID()
        do {
            let stores = try await NightcueStores(folder: folder)
            try await stores.nights.save(night(1))
            try await stores.selfChecks.save(score(math, 0.75))
        }
        let stores = try await NightcueStores(folder: folder)
        #expect(try await stores.nights.nights(last: 5).map(\.plan.night) == [night(1).plan.night])
        let found = try await stores.selfChecks.scores(from: evening, to: evening + 1)
        #expect(found == [score(math, 0.75)])
    }

    /// One odd number must not cost the record of a whole night.
    @Test func aNightWithNumbersThatAreNotFiniteIsKept() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        var odd = night(1)
        odd.plan.ceiling = DBFS(value: -.infinity)
        odd.cues[0].pDeep = .nan
        odd.cues[0].level = DBFS(value: .infinity)
        let store = try await NightcueStores(folder: folder).nights
        try await store.save(odd)
        let found = try #require(try await store.nights(last: 1).first)
        #expect(found.plan.ceiling.value == -.infinity)
        #expect(found.cues.count == 1)
        #expect(found.cues.first?.pDeep.isNaN == true)
        #expect(found.cues.first?.level.value == .infinity)
        #expect(found.lightsOut == odd.lightsOut)
    }

    @Test func deletingOneKindKeepsTheOthersAndLeavesNothingOfItself() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let stores = try await NightcueStores(folder: folder)
        let subject = Subject(
            id: UUID(), name: unusualName(), signatureID: SignatureID(rawValue: "sig-01"),
            studyApps: [], schedule: [])
        let (signature, scored) = (unusualName(), UUID())
        try await stores.subjects.save(subject)
        try await stores.nights.save(night(1, signature: signature))
        try await stores.selfChecks.save(score(scored, 0.5))
        #expect(try !files(holding: signature, under: folder).isEmpty)
        #expect(try !files(holding: scored, under: folder).isEmpty)

        try await stores.nights.deleteAll()
        #expect(try files(holding: signature, under: folder) == [])
        #expect(try await stores.nights.nights(last: 5).isEmpty)
        #expect(try await stores.subjects.all() == [subject])
        #expect(
            try await stores.selfChecks.scores(from: evening, to: evening + 1)
                == [score(scored, 0.5)])

        try await stores.selfChecks.deleteAll()
        #expect(try files(holding: scored, under: folder) == [])
        #expect(try await stores.subjects.all() == [subject])

        try await stores.nights.save(night(2))
        try await stores.subjects.deleteAll()
        #expect(try files(holding: subject.name, under: folder) == [])
        #expect(try await stores.nights.nights(last: 5).map(\.plan.night) == [night(2).plan.night])
    }

    @Test func erasingRemovesEveryKind() async throws {
        let folder = newFolder()
        defer { remove(folder) }
        let (signature, scored) = (unusualName(), UUID())
        do {
            let stores = try await NightcueStores(folder: folder)
            try await stores.nights.save(night(1, signature: signature))
            try await stores.selfChecks.save(score(scored, 0.5))
        }
        try await NightcueStores.erase(folder: folder)
        #expect(try files(holding: signature, under: folder) == [])
        #expect(try files(holding: scored, under: folder) == [])
        let stores = try await NightcueStores(folder: folder)
        #expect(try await stores.nights.nights(last: 5).isEmpty)
        #expect(try await stores.selfChecks.scores(from: evening, to: evening + 1).isEmpty)
    }
}

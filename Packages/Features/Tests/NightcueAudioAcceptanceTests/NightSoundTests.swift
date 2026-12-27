import Foundation
import NightcueCore
import Synchronization
import Testing

@testable import NightcueAudio

/// Task 9a: everything that sounds at night, on rendered samples. A cue of ones shows its gain directly.
struct NightSoundTests {
    private static let rate = 48_000.0
    private static let ones = [Float](repeating: 1, count: 2 * 48_000)
    private static let tolerance = 0.01

    private final class Flag: Sendable {
        private let value = Atomic(false)
        var isSet: Bool { value.load(ordering: .relaxed) }
        func set() { value.store(true, ordering: .relaxed) }
    }

    private func sound(noise: Double? = nil, ceiling: Double = -40) throws -> NightSound {
        let loop = try noise.map {
            try PinkNoise.loop(level: DBFS(value: $0), sampleRate: Self.rate)
        }
        return try NightSound(
            noise: loop, sampleRate: Self.rate, ceiling: DBFS(value: ceiling))
    }

    private func render(_ sound: NightSound, seconds: Double, piece: Int = 480) -> [Float] {
        var all = [Float](repeating: .nan, count: Int((seconds * Self.rate).rounded()))
        all.withUnsafeMutableBufferPointer { all in
            for start in stride(from: 0, to: all.count, by: piece) {
                let end = min(start + piece, all.count)
                sound.render(into: UnsafeMutableBufferPointer(rebasing: all[start..<end]))
            }
        }
        return all
    }

    private func decibels(_ value: Float) -> Double {
        value == 0 ? -160 : 20 * log10(Double(abs(value)))
    }

    private func gain(_ level: Double) -> Float { Float(pow(10, level / 20)) }

    private func loudest(_ samples: some Sequence<Float>) -> Float {
        samples.reduce(0) { max($0, abs($1)) }
    }

    /// Of the loudest second, at any position.
    private func loudestSecond(_ samples: [Float]) -> Double {
        let window = Int(Self.rate)
        var sum = samples[..<window].reduce(0.0) { $0 + Double($1) * Double($1) }
        var most = sum
        for index in window..<samples.count {
            let (new, old) = (Double(samples[index]), Double(samples[index - window]))
            sum += new * new - old * old
            most = max(most, sum)
        }
        return 10 * log10(most / Double(window))
    }

    // MARK: Ceiling

    @Test(arguments: [(-60.0, -60.0), (-40, -40), (-39.9, -40), (-20, -40), (0, -40)])
    func aCueIsNeverLouderThanTheCeiling(asked: Double, expected: Double) throws {
        let sound = try sound()
        try sound.play(Self.ones, level: DBFS(value: asked))
        let output = render(sound, seconds: 1)
        #expect(abs(decibels(output[24_000]) - expected) < Self.tolerance)
        #expect(loudest(output) <= gain(-40) * 1.0001)
    }

    @Test(arguments: [64, 480, 4_800]) func aSoundingCueDropsWithTheCeiling(piece: Int) throws {
        let sound = try sound()
        try sound.play(Self.ones, level: DBFS(value: -40))
        _ = render(sound, seconds: 0.5, piece: piece)
        #expect(try sound.lowerCeiling(byDecibels: 12).value == -52)
        let output = render(sound, seconds: 0.5, piece: piece)
        #expect(loudest(output[480...]) <= gain(-52) * 1.0001)
        #expect(abs(decibels(output[12_000]) + 52) < Self.tolerance)
    }

    @Test func theCeilingNeverRises() throws {
        let sound = try sound()
        for bad in [-0.1, -20, .nan, .infinity, -.infinity] {
            #expect(throws: NightAudioError.invalidCeilingReduction) {
                try sound.lowerCeiling(byDecibels: bad)
            }
            #expect(sound.ceiling.value == -40)
        }
        #expect(try sound.lowerCeiling(byDecibels: 0).value == -40)
        #expect(try sound.lowerCeiling(byDecibels: 500).value == -160)
        #expect(try sound.lowerCeiling(byDecibels: 3).value == -160)
        try sound.play(Self.ones, level: DBFS(value: 0))
        #expect(loudest(render(sound, seconds: 0.5)) <= gain(-160) * 1.0001)
    }

    @Test func reductionsFromManyThreadsAllCount() throws {
        let sound = try sound(ceiling: -10)
        DispatchQueue.concurrentPerform(iterations: 200) { _ in
            _ = try? sound.lowerCeiling(byDecibels: 0.25)
        }
        #expect(abs(sound.ceiling.value + 60) < 0.0001)
        // What the audio thread goes by, not only what is told.
        try sound.play(Self.ones, level: DBFS(value: 0))
        #expect(abs(decibels(render(sound, seconds: 0.5)[12_000]) + 60) < Self.tolerance)
    }

    /// Whatever comes first: once a reduction has returned, no later piece is louder, new cues included.
    @Test func noOrderOfCallsLetsALouderCueOut() async throws {
        let sound = try sound(ceiling: -10)
        let isOver = Flag()
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                while !isOver.isSet {
                    _ = try? sound.play(Self.ones, level: DBFS(value: 0))
                    await Task.yield()
                }
            }
            for step in 1...100 {
                let ceiling = (try? sound.lowerCeiling(byDecibels: 0.5).value) ?? 0
                #expect(abs(ceiling + 10 + Double(step) / 2) < 0.0001)
                // The first 10 ms are the fade.
                _ = render(sound, seconds: 0.01)
                #expect(loudest(render(sound, seconds: 0.03)) <= gain(ceiling) * 1.0001)
            }
            isOver.set()
        }
    }

    // MARK: One cue

    @Test(arguments: [(0.5, 0.5), (2.0, 2.0), (9.0, 5.0)])
    func aCueEndsByItself(length: Double, end: Double) throws {
        let sound = try sound()
        try sound.play(
            [Float](repeating: 1, count: Int(length * Self.rate)), level: DBFS(value: -40))
        let output = render(sound, seconds: 12)
        let last = try #require(output.lastIndex { $0 != 0 })
        #expect(Double(last) / Self.rate <= end + 0.0001)
        #expect(Double(last) / Self.rate > end - 0.02)
    }

    /// The old one is made of ones, the new one of minus ones. Both at once would show as neither.
    @Test func aNewCueWaitsForTheOldOne() throws {
        let sound = try sound()
        try sound.play(Self.ones, level: DBFS(value: -40))
        _ = render(sound, seconds: 0.5)
        try sound.play(Self.ones.map { -$0 }, level: DBFS(value: -40))
        let output = render(sound, seconds: 0.5)
        let firstNew = try #require(output.firstIndex { $0 < 0 })
        #expect(output[firstNew...].allSatisfy { $0 <= 0 }, "the old one is over by then")
        #expect(firstNew <= 960 + 1)
        #expect(output[..<firstNew].contains { $0 > 0 }, "it fades out")
        #expect(abs(decibels(output[12_000]) + 40) < Self.tolerance)
    }

    /// Only the last of several is heard, and none of them for a moment.
    @Test func cuesInOneBreathLeaveOnlyTheLast() throws {
        let sound = try sound()
        for _ in 0..<50 { try sound.play(Self.ones, level: DBFS(value: -40)) }
        try sound.play(Self.ones.map { -$0 }, level: DBFS(value: -40))
        #expect(render(sound, seconds: 0.5).allSatisfy { $0 <= 0 })
    }

    @Test func stoppedCuesNeverComeBack() throws {
        let sound = try sound(noise: nil)
        try sound.play(Self.ones, level: DBFS(value: -40))
        sound.stopCues()
        #expect(loudest(render(sound, seconds: 0.5)) == 0, "it had not begun")
        try sound.play(Self.ones, level: DBFS(value: -40))
        _ = render(sound, seconds: 0.5)
        sound.stopCues()
        let output = render(sound, seconds: 3)
        #expect(loudest(output[480...]) == 0)
        #expect(!sound.isCueSounding)
        try sound.play(Self.ones, level: DBFS(value: -40))
        #expect(loudest(render(sound, seconds: 0.1)) > 0, "a new one sounds")
    }

    /// While the audio thread renders all the time.
    @Test func playAndStopThatMeet() async throws {
        let sound = try sound()
        let isOver = Flag()
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                while !isOver.isSet { _ = render(sound, seconds: 0.005) }
            }
            for _ in 0..<300 {
                DispatchQueue.concurrentPerform(iterations: 4) { index in
                    if index == 0 {
                        sound.stopCues()
                    } else {
                        _ = try? sound.play(Self.ones, level: DBFS(value: -40))
                    }
                }
            }
            sound.stopCues()
            isOver.set()
        }
        _ = render(sound, seconds: 0.01)
        #expect(loudest(render(sound, seconds: 6)) == 0)
    }

    /// A cue that is still being prepared when everything is stopped, or when a newer one was asked for.
    @Test func aCueThatWasOvertakenNeverSounds() throws {
        let sound = try sound()
        let stopped = sound.newTurn()
        sound.stopCues()
        #expect(try sound.play(Self.ones, level: DBFS(value: -40), turn: stopped) == nil)
        #expect(loudest(render(sound, seconds: 0.2)) == 0)

        let (old, new) = (sound.newTurn(), sound.newTurn())
        let cue = try sound.play(Self.ones.map { -$0 }, level: DBFS(value: -40), turn: new)
        #expect(cue != nil)
        #expect(sound.latestStartedCue != cue)
        #expect(try sound.play(Self.ones, level: DBFS(value: -40), turn: old) == nil)
        let output = render(sound, seconds: 0.2)
        #expect(output.allSatisfy { $0 <= 0 } && loudest(output) > 0, "the newer one goes on")
        #expect(sound.latestStartedCue == cue)
        // The next one has only started once the old one has faded out.
        let next = try sound.play(Self.ones, level: DBFS(value: -40))
        _ = render(sound, seconds: 0.005)
        #expect(next != nil && sound.latestStartedCue == cue)
        _ = render(sound, seconds: 0.02)
        #expect(sound.latestStartedCue == next)
    }

    // MARK: Noise

    @Test(arguments: [(-60.0, -60.0), (-30, -30), (-29.9, -30), (0, -30)])
    func noiseIsNeverAbove30(asked: Double, expected: Double) throws {
        for rate in [44_100.0, 48_000] {
            let loop = try PinkNoise.loop(level: DBFS(value: asked), sampleRate: rate)
            #expect(Double(loop.count) >= 5 * rate, "too short, and it sounds like a rhythm")
        }
        let output = render(try sound(noise: asked), seconds: 25)
        let level = loudestSecond(output)
        #expect(level <= expected + 0.05)
        #expect(level > expected - 1)
    }

    /// Neither where the loop begins again nor anywhere else.
    @Test func theNoiseHasNoSeam() throws {
        let loop = try PinkNoise.loop(level: DBFS(value: -30), sampleRate: Self.rate)
        let steps = zip(loop, loop.dropFirst()).map { abs($1 - $0) }
        let seam = abs(try #require(loop.first) - (try #require(loop.last)))
        let sorted = steps.sorted()
        #expect(seam <= sorted[sorted.count * 999 / 1_000], "as small as any other step")
    }

    /// Noise from somewhere else, with one loud moment. `NightSound` is the second guard.
    @Test(arguments: [0.3, 0.9, 10]) func loudMomentsInTheNoiseAreTurnedDown(length: Double) throws
    {
        var noise = [Float](repeating: 0, count: Int(length * Self.rate))
        for index in 0..<48 { noise[index] = 1 }
        let sound = try NightSound(
            noise: noise, sampleRate: Self.rate, ceiling: DBFS(value: -40))
        let output = render(sound, seconds: 21)
        #expect(loudest(output) <= gain(-12) * 1.01)
        #expect(loudestSecond(output) <= -30 + 0.05)
    }

    /// Noise of ones shows its fades.
    @Test func theNoiseFadesInAndOut() throws {
        let noise = [Float](repeating: gain(-40), count: 48_000)
        let sound = try NightSound(noise: noise, sampleRate: Self.rate, ceiling: DBFS(value: -40))
        var output = [0] + render(sound, seconds: 0.5)
        sound.stopNoise()
        output += render(sound, seconds: 0.5)
        #expect(output.last == 0)
        let most = zip(output, output.dropFirst()).map { abs($1 - $0) }.max() ?? 0
        #expect(most <= gain(-40) / 480 * 1.01)
    }

    @Test func cuesDoNotTouchTheNoise() throws {
        let (alone, both) = (try sound(noise: -40), try sound(noise: -40))
        let expected = render(alone, seconds: 4)
        var output = render(both, seconds: 1)
        // A silent cue goes through everything, but adds nothing.
        try both.play(Self.ones.map { _ in 0 }, level: DBFS(value: -40))
        output += render(both, seconds: 1)
        both.stopCues()
        output += render(both, seconds: 2)
        #expect(zip(output, expected).allSatisfy { abs($0 - $1) < 1e-6 })
    }

    @Test func noiseStaysOffForGood() throws {
        let sound = try sound(noise: -40)
        _ = render(sound, seconds: 1)
        sound.stopNoise()
        #expect(loudest(render(sound, seconds: 12)[480...]) == 0)
        try sound.play(Self.ones, level: DBFS(value: -40))
        let cue = render(sound, seconds: 1)
        #expect(abs(decibels(cue[24_000]) + 40) < Self.tolerance, "cues go on without it")
        #expect(loudest(render(sound, seconds: 5)[48_000...]) == 0)
    }

    // MARK: Values, clicks, reports

    @Test func badValuesChangeNothing() throws {
        let sound = try sound()
        try sound.play(Self.ones, level: DBFS(value: -50))
        _ = render(sound, seconds: 0.2)
        for bad in [Double.nan, .infinity, -.infinity, 0.1] {
            #expect(throws: NightAudioError.invalidLevel) {
                try sound.play(Self.ones, level: DBFS(value: bad))
            }
            #expect(throws: NightAudioError.invalidLevel) {
                try NightSound(noise: nil, sampleRate: Self.rate, ceiling: DBFS(value: bad))
            }
            #expect(throws: NightAudioError.invalidLevel) {
                try PinkNoise.loop(level: DBFS(value: bad), sampleRate: Self.rate)
            }
        }
        #expect(abs(decibels(render(sound, seconds: 0.2)[4_800]) + 50) < Self.tolerance)
        #expect(
            try NightSound(
                noise: nil, sampleRate: Self.rate, ceiling: DBFS(value: -500)
            ).ceiling.value == -160)
    }

    @Test func badSamplesBecomeSilenceOrOne() throws {
        let bad: [Float] = [.nan, .infinity, -.infinity, 1e30, -1e30, 2]
        let samples = (0..<48_000).map { bad[$0 % bad.count] }
        let sound = try NightSound(
            noise: samples, sampleRate: Self.rate, ceiling: DBFS(value: 0))
        try sound.play(samples, level: DBFS(value: 0))
        #expect(render(sound, seconds: 2).allSatisfy { $0.isFinite && abs($0) <= 1 })
        for rate in [0, -1, .nan, .infinity] as [Double] {
            let sound = try NightSound(noise: samples, sampleRate: rate, ceiling: DBFS(value: 0))
            try sound.play(samples, level: DBFS(value: 0))
            #expect(loudest(render(sound, seconds: 0.1)) == 0)
        }
    }

    /// Ones, so every step comes from a gain. A 10 ms fade from full to nothing has 480 steps.
    @Test func nothingClicks() throws {
        let sound = try sound(ceiling: -20)
        var output = render(sound, seconds: 0.1)
        try sound.play(Self.ones, level: DBFS(value: -20))
        output += render(sound, seconds: 0.3)
        try sound.play(Self.ones, level: DBFS(value: -26))
        output += render(sound, seconds: 0.3)
        _ = try sound.lowerCeiling(byDecibels: 20)
        output += render(sound, seconds: 0.3)
        sound.stopCues()
        output += render(sound, seconds: 0.1)
        try sound.play(Self.ones, level: DBFS(value: -20))
        output += render(sound, seconds: 3)
        #expect(output.last == 0)
        let most = zip(output, output.dropFirst()).map { abs($1 - $0) }.max() ?? 0
        #expect(most <= gain(-20) / 480 * 1.01)
    }

    @Test(arguments: [-40.0, -160]) func theCueIsReportedAsLongAsItSounds(level: Double) throws {
        let sound = try sound(noise: -40)
        _ = render(sound, seconds: 0.01)
        #expect(!sound.isCueSounding)
        try sound.play(Self.ones, level: DBFS(value: level))
        for _ in 0..<199 {
            _ = render(sound, seconds: 0.01)
            #expect(sound.isCueSounding)
        }
        _ = render(sound, seconds: 0.03)
        #expect(!sound.isCueSounding)
        try sound.play(Self.ones, level: DBFS(value: level))
        _ = render(sound, seconds: 0.1)
        sound.stopCues()
        _ = render(sound, seconds: 0.02)
        #expect(!sound.isCueSounding)
        // In long pieces too: this one ends in the first 10 ms of 100.
        try sound.play([Float](repeating: 1, count: 240), level: DBFS(value: level))
        _ = render(sound, seconds: 0.1, piece: 4_800)
        #expect(sound.isCueSounding)
        _ = render(sound, seconds: 0.1, piece: 4_800)
        #expect(!sound.isCueSounding)
    }
}

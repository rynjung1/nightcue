import Foundation
import NightcueCore
import Testing

@testable import NightcueAudio

/// Task 6: the one place where a level becomes sound. A sound of ones makes the output the gain itself.
struct SoundRendererTests {
    static let rates = [44_100.0, 48_000]
    private static let fade = 0.01

    private func ones(_ seconds: Double, _ rate: Double) -> [Float] {
        [Float](repeating: 1, count: Int(seconds * rate))
    }

    /// The next part of the sound, in buffers of an odd size. The memory holds junk before.
    private func render(_ sound: SoundRenderer, _ seconds: Double, _ rate: Double) -> [Float] {
        var output: [Float] = []
        var left = Int(seconds * rate)
        while left > 0 {
            var buffer = [Float](repeating: 0.7, count: min(left, 233))
            buffer.withUnsafeMutableBufferPointer { sound.render(into: $0) }
            output += buffer
            left -= buffer.count
        }
        return output
    }

    private func largestStep(_ samples: [Float]) -> Float {
        zip(samples, samples.dropFirst()).map { abs($1 - $0) }.max() ?? 0
    }

    /// The step of a fade over 10 ms, twice over, so that its shape is free.
    private func softStep(_ change: Float, _ rate: Double) -> Float {
        2 * change / Float(Self.fade * rate)
    }

    @Test(arguments: rates) func aSoundStartsSoftlyAtItsLevel(rate: Double) throws {
        let sound = try SoundRenderer(
            samples: ones(1, rate), sampleRate: rate, level: DBFS(value: -20), loops: true)
        let output = render(sound, 0.5, rate)
        #expect(abs(try #require(output.first)) <= softStep(0.1, rate))
        #expect(largestStep(output) <= softStep(0.1, rate))
        #expect(output.allSatisfy { $0 <= 0.10001 })
        #expect(output.dropFirst(Int(Self.fade * rate) + 1).allSatisfy { abs($0 - 0.1) < 1e-5 })
    }

    @Test(arguments: rates) func aLowerLevelHoldsWithin10ms(rate: Double) throws {
        let sound = try SoundRenderer(
            samples: ones(1, rate), sampleRate: rate, level: DBFS(value: -20), loops: true)
        _ = render(sound, 0.1, rate)
        try sound.setLevel(DBFS(value: -40))
        let down = render(sound, 0.1, rate)
        #expect(largestStep([0.1] + down) <= softStep(0.09, rate))
        #expect(zip(down, down.dropFirst()).allSatisfy { $1 <= $0 }, "it never rises on the way")
        #expect(down.dropFirst(Int(Self.fade * rate) + 1).allSatisfy { abs($0 - 0.01) < 1e-5 })
        try sound.setLevel(DBFS(value: -20))
        let up = render(sound, 0.1, rate)
        #expect(largestStep([0.01] + up) <= softStep(0.09, rate))
        #expect(up.allSatisfy { $0 <= 0.10001 })
    }

    /// The next change comes before the fade is over.
    @Test func aChangeDuringAFadeMakesNoJump() throws {
        let rate = 48_000.0
        let sound = try SoundRenderer(
            samples: ones(1, rate), sampleRate: rate, level: DBFS(value: -20), loops: true)
        var output = render(sound, 0.004, rate)
        for level in [-40.0, -20, -60, -26] {
            try sound.setLevel(DBFS(value: level))
            output += render(sound, 0.004, rate)
        }
        #expect(largestStep(output) <= softStep(0.1, rate))
        #expect(output.allSatisfy { (0...0.10001).contains($0) })
    }

    @Test func badLevelsChangeNothing() throws {
        let rate = 48_000.0
        for value in [Double.nan, .infinity, -.infinity, 0.5] {
            #expect(throws: NightAudioError.invalidLevel) {
                try SoundRenderer(
                    samples: ones(1, rate), sampleRate: rate, level: DBFS(value: value), loops: true
                )
            }
        }
        let sound = try SoundRenderer(
            samples: ones(1, rate), sampleRate: rate, level: DBFS(value: -40), loops: true)
        _ = render(sound, 0.1, rate)
        for value in [Double.nan, .infinity, -.infinity, 0.5] {
            #expect(throws: NightAudioError.invalidLevel) {
                try sound.setLevel(DBFS(value: value))
            }
        }
        #expect(render(sound, 0.1, rate).allSatisfy { abs($0 - 0.01) < 1e-5 })
    }

    @Test(arguments: rates) func aStopIsSoftAndForGood(rate: Double) throws {
        let sound = try SoundRenderer(
            samples: ones(1, rate), sampleRate: rate, level: DBFS(value: -20), loops: true)
        _ = render(sound, 0.1, rate)
        #expect(!sound.isFinished)
        sound.stop()
        let output = render(sound, 0.1, rate)
        #expect(largestStep([0.1] + output) <= softStep(0.1, rate))
        #expect(output.dropFirst(Int(Self.fade * rate) + 1).allSatisfy { $0 == 0 })
        #expect(sound.isFinished)
        try sound.setLevel(DBFS(value: -20))
        #expect(render(sound, 0.5, rate).allSatisfy { $0 == 0 })
        #expect(sound.isFinished)
    }

    @Test func aSoundStoppedBeforeItsFirstBufferIsNeverHeard() throws {
        let sound = try SoundRenderer(
            samples: ones(1, 48_000), sampleRate: 48_000, level: DBFS(value: -20), loops: true)
        sound.stop()
        #expect(render(sound, 0.5, 48_000).allSatisfy { $0 == 0 })
        #expect(sound.isFinished)
    }

    /// One pass, softly to its end, and never longer than 5 s, whatever the sound is.
    @Test(arguments: [1.0, 4, 60]) func aCueEndsByItself(seconds: Double) throws {
        let rate = 48_000.0
        let sound = try SoundRenderer(
            samples: ones(seconds, rate), sampleRate: rate, level: DBFS(value: -20), loops: false)
        let output = render(sound, 6, rate)
        let end = min(seconds, 5)
        #expect(largestStep(output) <= softStep(0.1, rate))
        #expect(abs(output[Int((end - 0.05) * rate)] - 0.1) < 1e-5)
        #expect(output.dropFirst(Int(end * rate)).allSatisfy { $0 == 0 })
        #expect(sound.isFinished)
    }

    /// Cues play once. A stop holds for them too: at the start, on the way, and in the soft end.
    @Test(arguments: [0.004, 0.5, 0.995]) func aCueCanBeStopped(after seconds: Double) throws {
        let rate = 48_000.0
        let sound = try SoundRenderer(
            samples: ones(1, rate), sampleRate: rate, level: DBFS(value: -20), loops: false)
        let before = render(sound, seconds, rate)
        sound.stop()
        let after = render(sound, 1, rate)
        #expect(largestStep(before + after) <= 2 * softStep(0.1, rate))
        #expect(zip(after, after.dropFirst()).allSatisfy { $1 <= $0 })
        #expect(after.dropFirst(Int(Self.fade * rate) + 1).allSatisfy { $0 == 0 })
        #expect(sound.isFinished)
    }

    /// The ceiling can fall while a cue sounds.
    @Test(arguments: [0.004, 0.5, 0.995]) func aCueCanBeLowered(after seconds: Double) throws {
        let rate = 48_000.0
        let sound = try SoundRenderer(
            samples: ones(1, rate), sampleRate: rate, level: DBFS(value: -20), loops: false)
        let before = render(sound, seconds, rate)
        try sound.setLevel(DBFS(value: -40))
        let after = render(sound, 1, rate)
        // Two fades at once in the soft end.
        #expect(largestStep(before + after) <= 2 * softStep(0.1, rate))
        #expect(after.dropFirst(Int(Self.fade * rate) + 1).allSatisfy { $0 <= 0.010001 })
        #expect(after.dropFirst(Int((1 - seconds) * rate) + 1).allSatisfy { $0 == 0 })
        #expect(sound.isFinished)
    }

    @Test func aLoopGoesOnWithoutAGap() throws {
        let rate = 48_000.0
        let id = try #require(SignatureCatalog.subjects.first)
        let samples = try #require(SignatureCatalog.samples(for: id, sampleRate: rate))
        let sound = try SoundRenderer(
            samples: samples, sampleRate: rate, level: DBFS(value: -20), loops: true)
        let output = render(sound, 10, rate)
        let start = Int(0.02 * rate)
        for index in start..<output.count {
            let expected = samples[index % samples.count] * 0.1
            guard abs(output[index] - expected) < 1e-5 else {
                Issue.record("differs at frame \(index)")
                return
            }
        }
        #expect(!sound.isFinished)
    }

    /// Broken samples must not become a loud sound.
    @Test func brokenSamplesNeverPassTheLevel() throws {
        let samples: [Float] = [.nan, .infinity, -.infinity, 50, -50, 1, -1, 0]
        let sound = try SoundRenderer(
            samples: samples, sampleRate: 48_000, level: DBFS(value: -40), loops: true)
        let output = render(sound, 0.2, 48_000)
        #expect(output.allSatisfy { $0.isFinite && abs($0) <= 0.010001 })
        let empty = try SoundRenderer(
            samples: [], sampleRate: 48_000, level: DBFS(value: -40), loops: true)
        #expect(render(empty, 0.1, 48_000).allSatisfy { $0 == 0 })
        #expect(empty.isFinished)
    }

    /// Levels change on other threads while the audio thread renders.
    @Test func aStopWinsAgainstLevelsFromOtherThreads() throws {
        let rate = 48_000.0
        let sound = try SoundRenderer(
            samples: ones(1, rate), sampleRate: rate, level: DBFS(value: -20), loops: true)
        DispatchQueue.concurrentPerform(iterations: 4) { worker in
            if worker == 0 {
                let output = render(sound, 5, rate)
                #expect(output.allSatisfy { (0...0.10001).contains($0) })
                #expect(largestStep(output) <= softStep(0.1, rate))
            } else {
                for round in 0..<2_000 {
                    try? sound.setLevel(DBFS(value: round.isMultiple(of: 2) ? -20 : -60))
                    if worker == 1, round == 1_000 { sound.stop() }
                }
            }
        }
        #expect(render(sound, 0.02, rate).suffix(400).allSatisfy { $0 == 0 })
        #expect(render(sound, 0.5, rate).allSatisfy { $0 == 0 })
    }
}

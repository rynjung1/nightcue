import Foundation
import NightcueCore
import Testing

@testable import NightcueAudio

/// What the renderer promises beyond the acceptance tests.
struct SoundRendererUnitTests {
    private let rate = 48_000.0

    private func ones(_ frames: Int = 48_000) -> [Float] { [Float](repeating: 1, count: frames) }

    private func render(_ sound: SoundRenderer, _ frames: Int) -> [Float] {
        var output = [Float](repeating: 0.7, count: frames)
        output.withUnsafeMutableBufferPointer { sound.render(into: $0) }
        return output
    }

    /// A lower level holds 10 ms after it was asked for, however many others follow in the meantime.
    @Test func aSeriesOfLowerLevelsPutsNoneOff() throws {
        let sound = try SoundRenderer(
            samples: ones(), sampleRate: rate, level: DBFS(value: -20), loops: true)
        _ = render(sound, 4_800)
        var output: [Float] = []
        for index in 0..<20 {
            try sound.setLevel(DBFS(value: -40 - Double(index)))
            output += render(sound, 48)  // 1 ms
        }
        for index in 0..<10 {
            let gain = Levels.gain(of: DBFS(value: -40 - Double(index)))
            #expect(output[(index + 10) * 48] <= gain * 1.0001, "level \(index)")
        }
        #expect(zip(output, output.dropFirst()).allSatisfy { $1 <= $0 })
    }

    /// A stop while the sound still fades to a lower level, or comes back up.
    @Test(arguments: [-40.0, -10]) func aStopDuringAFadeIsSilentIn10ms(level: Double) throws {
        let sound = try SoundRenderer(
            samples: ones(), sampleRate: rate, level: DBFS(value: -20), loops: true)
        _ = render(sound, 4_800)
        try sound.setLevel(DBFS(value: level))
        _ = render(sound, 240)
        sound.stop()
        let output = render(sound, 960)
        #expect(output.dropFirst(480).allSatisfy { $0 == 0 })
        #expect(sound.isFinished)
    }

    @Test func aLevelOfSilenceIsNotAStop() throws {
        let sound = try SoundRenderer(
            samples: ones(), sampleRate: rate, level: DBFS(value: -160), loops: true)
        #expect(render(sound, 4_800).allSatisfy { $0 == 0 })
        #expect(!sound.isFinished)
        try sound.setLevel(DBFS(value: -20))
        #expect(abs(try #require(render(sound, 4_800).last) - 0.1) < 1e-5)
    }

    @Test func ratesWithoutSenseGiveSilence() throws {
        for rate in [0, -48_000, Double.nan, .infinity, 1e300] {
            for loops in [true, false] {
                let sound = try SoundRenderer(
                    samples: ones(), sampleRate: rate, level: DBFS(value: -20), loops: loops)
                #expect(sound.isFinished)
                #expect(render(sound, 480).allSatisfy { $0 == 0 })
            }
        }
    }

    /// Sounds shorter than a fade, down to a single sample, and buffers longer than the sound.
    @Test func veryShortSoundsStaySafe() throws {
        for frames in [1, 2, 100, 700] {
            let once = try SoundRenderer(
                samples: ones(frames), sampleRate: rate, level: DBFS(value: -20), loops: false)
            let output = render(once, 2_000)
            #expect(output.allSatisfy { (0...0.10001).contains($0) })
            #expect(output.dropFirst(frames - 1).allSatisfy { $0 == 0 })
            #expect(once.isFinished)

            let loop = try SoundRenderer(
                samples: ones(frames), sampleRate: rate, level: DBFS(value: -20), loops: true)
            #expect(render(loop, 2_000).dropFirst(480).allSatisfy { abs($0 - 0.1) < 1e-5 })
            #expect(!loop.isFinished)
        }
    }

    @Test func anEmptyBufferIsFine() throws {
        let sound = try SoundRenderer(
            samples: ones(), sampleRate: rate, level: DBFS(value: -20), loops: true)
        sound.render(into: UnsafeMutableBufferPointer(start: nil, count: 0))
        #expect(!sound.isFinished)
    }
}

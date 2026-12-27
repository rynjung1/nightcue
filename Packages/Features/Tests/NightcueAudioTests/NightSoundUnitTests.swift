import Foundation
import NightcueCore
import Synchronization
import Testing

@testable import NightcueAudio

/// The handover of a cue to the audio thread, and what the acceptance tests don't ask.
@Suite struct NightSoundUnitTests {
    private static let rate = 48_000.0
    private static let steady = [Float](repeating: 1, count: 48_000)

    private func night(noise: [Float]? = nil, ceiling: Double = -20) throws -> NightSound {
        try NightSound(noise: noise, sampleRate: Self.rate, ceiling: DBFS(value: ceiling))
    }
    private func rendered(_ sound: NightSound, _ frames: Int = 480) -> [Float] {
        var output = [Float](repeating: 0.7, count: frames)
        output.withUnsafeMutableBufferPointer { sound.render(into: $0) }
        return output
    }
    private func gain(_ level: Double) -> Float { Levels.gain(of: DBFS(value: level)) }

    // MARK: Memory

    /// The audio thread is through with it, but only a later call frees it.
    @Test func aCueIsLetGoByALaterCall() throws {
        let sound = try night()
        try sound.play([1, 1, 1], level: DBFS(value: -40))
        _ = rendered(sound)
        #expect(sound.heldCues == 1)
        sound.stopCues()
        #expect(sound.heldCues == 0)
    }

    /// While the old one fades out it must stay, however many come meanwhile. Those are never taken.
    @Test func aCueThatSoundsStaysInMemory() throws {
        let sound = try night()
        try sound.play(Self.steady, level: DBFS(value: -40))
        _ = rendered(sound)
        for _ in 0..<10 { try sound.play(Self.steady, level: DBFS(value: -40)) }
        #expect(sound.heldCues == 2)
        sound.stopCues()
        #expect(sound.heldCues == 1)
        _ = rendered(sound)
        sound.stopCues()
        #expect(sound.heldCues == 0)
        #expect(rendered(sound).allSatisfy { $0 == 0 })
    }

    /// Everything at once, while the audio thread renders. With the thread and address sanitizers it says more.
    @Test func manyCallsWhileItRenders() async throws {
        let sound = try night(ceiling: -30)
        let isDone = Mutex(false)
        let loudest = Mutex<Float>(0)
        let ended = DispatchSemaphore(value: 0)
        let audioThread = Thread {
            var buffer = [Float](repeating: 0, count: 700)
            while !isDone.withLock({ $0 }) {
                buffer.withUnsafeMutableBufferPointer { sound.render(into: $0) }
                let peak = buffer.map(abs).max() ?? 1
                loudest.withLock { $0 = max($0, peak) }
            }
            ended.signal()
        }
        audioThread.start()
        await withTaskGroup(of: Void.self) { group in
            for number in 0..<4 {
                group.addTask {
                    for _ in 0..<300 {
                        switch number {
                        case 0: sound.stopCues()
                        case 1: _ = try? sound.lowerCeiling(byDecibels: 0.01)
                        default: try? sound.play(Self.steady, level: DBFS(value: 0))
                        }
                    }
                }
            }
        }
        isDone.withLock { $0 = true }
        await withCheckedContinuation { done in
            DispatchQueue.global().async {
                ended.wait()
                done.resume()
            }
        }
        #expect(loudest.withLock { $0 } <= gain(-30))
        #expect(abs(sound.ceiling.value + 33) < 0.001)
        sound.stopCues()
        // At most the one that sounded last.
        #expect(sound.heldCues <= 1)
        _ = rendered(sound)
        #expect(rendered(sound).allSatisfy { $0 == 0 })
        #expect(!sound.isCueSounding)
    }

    // MARK: Long pieces

    /// iOS may ask for much more than 10 ms at once. The new cue doesn't wait for the next piece.
    @Test func aReplacementFitsIntoOnePiece() throws {
        let sound = try night()
        try sound.play(Self.steady, level: DBFS(value: -40))
        _ = rendered(sound, 4_800)
        try sound.play(Self.steady, level: DBFS(value: -30))
        let piece = rendered(sound, 4_800)
        // The old one falls to nothing, and only then the new one rises.
        let turn = try #require(piece.firstIndex(of: 0))
        #expect(turn < 480)
        #expect(zip(piece[..<turn], piece[..<turn].dropFirst()).allSatisfy { $0 >= $1 })
        #expect(piece[turn...].max() == gain(-30))
        #expect(piece[1_000...].allSatisfy { $0 == gain(-30) })
    }

    @Test func aLimitOfTheRendererFadesLikeALevel() throws {
        let renderer = try SoundRenderer(
            samples: Self.steady, sampleRate: Self.rate, level: DBFS(value: -20), loops: true)
        let piece = { (limit: Float) in
            var output = [Float](repeating: 0.7, count: 480)
            output.withUnsafeMutableBufferPointer { renderer.render(into: $0, atMost: limit) }
            return output
        }
        #expect(piece(1).last == gain(-20))
        let lower = piece(gain(-40))
        #expect(lower.last == gain(-40))
        #expect(zip(lower, lower.dropFirst()).allSatisfy { $0 - $1 < gain(-20) / 400 })
    }

    // MARK: Cues and noise

    /// Silent, but it counts as sounding for as long as it lasts.
    @Test func aCueAtSilenceIsReported() throws {
        let sound = try night()
        #expect(!sound.isCueSounding)
        try sound.play([Float](repeating: 1, count: 960), level: DBFS(value: -200))
        for _ in 0..<2 {
            #expect(rendered(sound).allSatisfy { $0 == 0 })
            #expect(sound.isCueSounding)
        }
        _ = rendered(sound)
        #expect(!sound.isCueSounding)
    }

    /// The noise is made elsewhere. A mistake there must not be heard either.
    @Test func noiseThatIsTooLoudIsTurnedDown() throws {
        let wild = (0..<96_000).map { $0 == 7 ? Float.nan : $0 % 2 == 0 ? 3 : -3 }
        let sound = try night(noise: wild)
        _ = rendered(sound)
        let second = rendered(sound, 48_000)
        let square = second.reduce(0.0) { $0 + Double($1) * Double($1) } / 48_000
        #expect(square.squareRoot() <= pow(10, -30.0 / 20) && square > 0)
    }

    /// Noise that is quiet enough stays as it is.
    @Test func quietNoiseIsNotChanged() throws {
        let noise = try PinkNoise.loop(level: DBFS(value: -45), sampleRate: Self.rate)
        #expect(PinkNoise.limited(noise, sampleRate: Self.rate) == noise)
        let loudest = try PinkNoise.loop(level: DBFS(value: 0), sampleRate: Self.rate)
        #expect(PinkNoise.limited(loudest, sampleRate: Self.rate) == loudest)
    }

    @Test(arguments: [Double.nan, .infinity, 0, -48_000, 1e300])
    func aRateThatMakesNoSenseIsSilence(rate: Double) throws {
        #expect(try PinkNoise.loop(level: DBFS(value: -40), sampleRate: rate).isEmpty)
        let sound = try NightSound(
            noise: Self.steady, sampleRate: rate, ceiling: DBFS(value: -20))
        try sound.play(Self.steady, level: DBFS(value: -20))
        #expect(rendered(sound, 1_000).allSatisfy { $0 == 0 })
        #expect(!sound.isCueSounding)
    }
}

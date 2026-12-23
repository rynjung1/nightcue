import AVFoundation
import Testing

@testable import S2NightAudio

@MainActor
struct SoundTests {
    @Test(arguments: [44_100.0, 48_000]) func renderedNoiseStaysUnderTheLimit(rate: Double) throws {
        try expectNoiseUnderTheLimit(rate: rate, channels: 2)
    }

    @Test(arguments: [44_100.0, 48_000]) func noiseLimitHoldsOnOneChannel(rate: Double) throws {
        try expectNoiseUnderTheLimit(rate: rate, channels: 1)
    }

    @Test func moreChannelsAreRefused() {
        #expect(throws: AudioFailure.self) {
            try offlinePlayer(try #require(NoiseLevel(-30)), sampleRate: 48_000, channels: 4)
        }
    }

    /// iOS may add up the channels, for one earbud or the Mono Audio setting. With every channel by
    /// itself below the limit, averaging them stays below it too.
    @Test(arguments: [44_100.0, 48_000], [1, 2])
    func foldedNoiseStaysUnderTheLimit(rate: Double, channels: Int) throws {
        let (sum, _) = try loudest(rate: rate, channels: channels)
        #expect(sum.level <= -30)
        #expect(sum.level > -30.1)  // nothing on the way changes the level
        #expect(sum.peak <= -12)
    }

    private func expectNoiseUnderTheLimit(rate: Double, channels: Int) throws {
        let (_, each) = try loudest(rate: rate, channels: channels)
        #expect(each.count == channels)
        for channel in each {
            #expect(channel.level <= -30)
            #expect(channel.level > -37)  // it does play
            #expect(channel.peak <= -12)
        }
    }

    /// The loudest second and the peak, in dBFS, of all channels added up and of each. For 11 s at the
    /// highest setting, so past the seam of the loop.
    private func loudest(rate: Double, channels: Int) throws
        -> (sum: (level: Double, peak: Double), each: [(level: Double, peak: Double)])
    {
        let player = try offlinePlayer(
            try #require(NoiseLevel(0)), sampleRate: rate, channels: AVAudioChannelCount(channels))
        let rendered = try renderChannels(player, frames: Int(rate) * 11)
        #expect(rendered.allSatisfy { $0.count == Int(rate) * 11 })
        var sum = [Float](repeating: 0, count: Int(rate) * 11)
        for channel in rendered {
            for frame in channel.indices { sum[frame] += channel[frame] }
        }
        return (measure(sum, rate: rate), rendered.map { measure($0, rate: rate) })
    }

    private func measure(_ samples: [Float], rate: Double) -> (level: Double, peak: Double) {
        var sums = [0.0]
        for sample in samples {
            sums.append(sums[sums.count - 1] + Double(sample) * Double(sample))
        }
        let second = Int(rate)
        var loudest = 0.0
        for start in 0...(samples.count - second) {
            loudest = max(loudest, sums[start + second] - sums[start])
        }
        let peak = samples.map(abs).max() ?? 0
        return (10 * log10(loudest / rate), 20 * log10(Double(peak)))
    }

    @Test(arguments: [44_100.0, 48_000]) func noiseIsSilentWithin50ms(rate: Double) async throws {
        for change in [
            AudioChange.route([FakeHardware.speaker]), .interruptionBegan, .engineConfiguration,
            .mediaServicesReset,
        ] {
            let night = Night()
            let player = try offlinePlayer(try #require(NoiseLevel(-30)), sampleRate: rate)
            await night.check()
            night.hardware.player = player
            await night.controller.start(noiseLevel: -30)
            #expect(night.controller.isRunning)
            let before = try render(player, frames: Int(rate))
            #expect(before.suffix(100).contains { $0 != 0 })

            night.hardware.outputs = [FakeHardware.speaker]
            night.hardware.onChange?(change)
            let after = try render(player, frames: Int(rate))
            #expect(after.count == Int(rate))
            #expect(after.dropFirst(Int(rate * 0.05)).allSatisfy { $0 == 0 })
        }
    }

    /// What the app calls. The engine is off at once, and even a new start of it stays silent.
    @Test func aStoppedPlayerStaysSilent() throws {
        let player = try offlinePlayer(try #require(NoiseLevel(-30)), sampleRate: 48_000)
        let before = try render(player, frames: 48_000)
        #expect(before.suffix(100).contains { $0 != 0 })
        player.stop()
        #expect(!player.engine.isRunning)

        try player.engine.start()
        let after = try render(player, frames: 48_000)
        #expect(after.count == 48_000)
        #expect(after.dropFirst(2_400).allSatisfy { $0 == 0 })
    }

    // MARK: Levels

    private func levels(_ samples: [Float], rate: Double, buffers: [Int]) throws -> [Level] {
        var meter = try #require(LevelMeter(sampleRate: rate))
        var levels: [Level] = []
        var start = 0
        var turn = 0
        while start < samples.count {
            let end = min(start + buffers[turn % buffers.count], samples.count)
            levels += samples[start..<end].withUnsafeBufferPointer {
                meter.add([$0], at: Date(timeIntervalSince1970: Double(start) / rate))
            }
            start = end
            turn += 1
        }
        return levels
    }

    @Test(arguments: [44_100.0, 48_000]) func windowsAreExactly100ms(rate: Double) throws {
        let window = Int(rate) / 10
        // Each window has a level of its own, so a boundary that is one frame off shows.
        let gains = (0..<20).map { Float($0 % 2 == 0 ? 1 : 0) }
        let samples = gains.flatMap { [Float](repeating: $0, count: window) }
        for buffers in [[4_800], [1], [1_024], [333, 4_096, 7, 9_999], [samples.count]] {
            let levels = try levels(samples, rate: rate, buffers: buffers)
            #expect(levels.map(\.dBFS) == gains.map { $0 == 1 ? 0 : -160 })
            for (index, level) in levels.enumerated() {
                #expect(abs(level.start.timeIntervalSince1970 - Double(index) / 10) < 0.001)
            }
        }
        // One frame short of a window gives nothing.
        #expect(
            try levels([Float](repeating: 1, count: window - 1), rate: rate, buffers: [512]).isEmpty
        )
    }

    @Test func levelsStayInRange() throws {
        let cases: [(Float, Double)] = [
            (0, -160), (1, 0), (0.1, -20), (100, 0), (1e-20, -160), (.greatestFiniteMagnitude, 0),
            (.nan, -160), (.infinity, -160), (-.infinity, -160),
        ]
        for (sample, expected) in cases {
            let levels = try levels(
                [Float](repeating: sample, count: 4_800), rate: 48_000, buffers: [1_000])
            #expect(levels.count == 1)
            let level = try #require(levels.first?.dBFS)
            #expect(level.isFinite && (-160...0).contains(level))
            #expect(abs(level - expected) < 0.001)
        }
    }
}

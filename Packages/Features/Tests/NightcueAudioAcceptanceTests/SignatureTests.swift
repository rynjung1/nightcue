import Foundation
import NightcueCore
import Testing

@testable import NightcueAudio

/// Task 5: eight signature sounds and one control sound.
struct SignatureTests {
    static let rates = [44_100.0, 48_000]
    private var all: [SignatureID] { SignatureCatalog.subjects + [SignatureCatalog.control] }

    private func sound(_ id: SignatureID, _ rate: Double = 48_000) throws -> [Float] {
        try #require(SignatureCatalog.samples(for: id, sampleRate: rate), "\(id.rawValue)")
    }

    @Test func catalogHoldsEightSoundsAndAControl() {
        #expect(
            SignatureCatalog.subjects.map(\.rawValue) == [
                "sig-01", "sig-02", "sig-03", "sig-04", "sig-05", "sig-06", "sig-07", "sig-08",
            ])
        #expect(SignatureCatalog.control.rawValue == "sig-control")
    }

    @Test func unknownSoundsAndRatesGiveNothing() {
        for name in ["", "sig-00", "sig-09", "SIG-01", "control"] {
            #expect(
                SignatureCatalog.samples(for: SignatureID(rawValue: name), sampleRate: 48_000)
                    == nil)
        }
        for rate in [0, -48_000, Double.nan, .infinity] {
            #expect(
                SignatureCatalog.samples(for: SignatureCatalog.control, sampleRate: rate) == nil)
        }
    }

    @Test(arguments: rates) func soundsLastTwoToFourSeconds(rate: Double) throws {
        for id in all {
            let seconds = Double(try sound(id, rate).count) / rate
            #expect((2...4).contains(seconds), "\(id.rawValue): \(seconds) s")
            let other = Double(try sound(id, 48_000).count) / 48_000
            #expect(abs(seconds - other) < 0.001, "\(id.rawValue) depends on the sample rate")
        }
    }

    @Test func soundsAreAlwaysTheSame() throws {
        for id in all { #expect(try sound(id) == sound(id), "\(id.rawValue)") }
    }

    /// A level is a gain. So no sample may be louder than 1, or the ceiling would not hold.
    @Test(arguments: rates) func soundsNeverPassTheirLevel(rate: Double) throws {
        for id in all {
            let samples = try sound(id, rate)
            #expect(samples.allSatisfy { $0.isFinite && abs($0) <= 1 }, "\(id.rawValue)")
        }
    }

    /// The hearing check may use another sound than the cues, so the same gain must sound equally loud.
    /// The loudest moment counts, not the mean: it is what is heard first, and what could wake.
    @Test(arguments: rates) func soundsAreEquallyLoud(rate: Double) throws {
        let levels = try all.map {
            SoundAnalysis.loudestMoment(try sound($0, rate), sampleRate: rate)
        }
        let lowest = try #require(levels.min())
        let highest = try #require(levels.max())
        #expect(highest - lowest <= 1, "\(zip(all.map(\.rawValue), levels).map { "\($0) \($1)" })")
        #expect(lowest >= -20, "too weak to be heard at a normal volume")
    }

    @Test func soundsAreSoft() throws {
        for id in all {
            let samples = try sound(id)
            // Low enough to be soft, high enough for the speaker of a phone.
            let share = SoundAnalysis.energyShare(samples, sampleRate: 48_000, from: 150, to: 2_500)
            #expect(share >= 0.99, "\(id.rawValue): \(share)")
            // No sudden start, also where the loop begins again.
            let envelope = SoundAnalysis.envelope(samples, sampleRate: 48_000)
            let loudest = try #require(envelope.max())
            for (index, value) in envelope.enumerated() {
                let before = envelope[(index + envelope.count - 1) % envelope.count]
                #expect(value - before <= loudest * 0.25, "\(id.rawValue) at \(index * 10) ms")
            }
        }
    }

    @Test(arguments: rates) func loopsHaveNoSeam(rate: Double) throws {
        for id in all {
            let samples = try sound(id, rate)
            let first = try #require(samples.first)
            let last = try #require(samples.last)
            let largest = zip(samples, samples.dropFirst()).map { abs($1 - $0) }.max() ?? 0
            #expect(abs(first - last) <= largest, "\(id.rawValue)")
        }
    }

    @Test func soundsAreDistinct() throws {
        let sounds = try all.map { try sound($0) }
        for first in all.indices {
            for second in all.indices where second > first {
                let likeness = SoundAnalysis.likeness(sounds[first], sounds[second])
                #expect(
                    likeness <= 0.5, "\(all[first].rawValue), \(all[second].rawValue): \(likeness)")
            }
        }
    }

    /// On an adaptation night the control must not remind of a subject. The bowl is the most like it.
    @Test func controlHasAnotherPitchThanTheBowl() throws {
        let bowl = try sound(SignatureID(rawValue: "sig-02"))
        let control = try sound(SignatureCatalog.control)
        let ratio =
            SoundAnalysis.strongestTone(control, sampleRate: 48_000)
            / SoundAnalysis.strongestTone(bowl, sampleRate: 48_000)
        #expect(abs(12 * log2(ratio)) >= 3, "\(12 * log2(ratio)) semitones")
    }
}

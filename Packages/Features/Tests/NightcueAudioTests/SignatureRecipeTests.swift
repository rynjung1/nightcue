import NightcueCore
import Testing

@testable import NightcueAudio

/// What the recipes promise beyond the acceptance tests.
struct SignatureRecipeTests {
    private let recipes = SignatureRecipe.subjects + [SignatureRecipe.control]

    /// So a single pass is a whole sound: a cue that plays one is never cut off.
    @Test func everyNoteLiesInsideTheLoop() {
        for recipe in recipes {
            for note in recipe.notes {
                #expect(note.start >= 0, "\(recipe.name)")
                #expect(note.start + note.length <= recipe.seconds, "\(recipe.name)")
                #expect(
                    note.length >= recipe.timbre.attack + recipe.timbre.release, "\(recipe.name)")
            }
        }
    }

    /// No tone can fold back into the sound at the lowest sample rate.
    @Test func everyToneFitsTheLowestRate() {
        for recipe in recipes {
            let highest = recipe.notes.map { max($0.frequency, $0.glidesTo ?? 0) }.max() ?? 0
            let ratio = recipe.timbre.partials.map(\.ratio).max() ?? 0
            #expect(highest * ratio < SignatureCatalog.sampleRates.lowerBound / 2, "\(recipe.name)")
        }
    }

    @Test func eachPassStartsAndEndsInSilence() throws {
        for recipe in recipes {
            let samples = SignatureSynth.render(recipe, sampleRate: 48_000)
            let first = try #require(samples.prefix(480).map(abs).max())
            let last = try #require(samples.suffix(480).map(abs).max())
            #expect(first < 0.001, "\(recipe.name)")
            #expect(last < 0.001, "\(recipe.name)")
        }
    }

    /// The limit on the peak would make a sound softer than the others. No recipe may need it.
    @Test func noSoundReachesTheLimit() throws {
        for recipe in recipes {
            for rate in [8_000.0, 48_000, 96_000] {
                let peak = try #require(
                    SignatureSynth.render(recipe, sampleRate: rate).map(abs).max())
                #expect(peak < 0.9, "\(recipe.name) at \(rate)")
                #expect(peak > 0.05, "\(recipe.name) at \(rate)")
            }
        }
    }

    @Test func ratesOutsideTheRangeGiveNothing() {
        let id = SignatureCatalog.control
        #expect(SignatureCatalog.samples(for: id, sampleRate: 7_999) == nil)
        #expect(SignatureCatalog.samples(for: id, sampleRate: 384_001) == nil)
        #expect(SignatureCatalog.samples(for: id, sampleRate: 8_000) != nil)
    }

    /// 0 dB at 1 kHz, and two values from the table of the standard.
    @Test func weightingFollowsTheStandard() {
        #expect(abs(SignatureSynth.weighting(at: 1_000) - 1) < 0.01)
        #expect(abs(SignatureSynth.weighting(at: 200) - 0.285) < 0.005)  // -10.9 dB
        #expect(abs(SignatureSynth.weighting(at: 2_500) - 1.161) < 0.01)  // +1.3 dB
    }
}

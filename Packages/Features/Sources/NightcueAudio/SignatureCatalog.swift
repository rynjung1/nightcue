import Foundation
import NightcueCore

/// The sounds that can stand for a subject, and the one that stands for none.
public enum SignatureCatalog {
    public static let subjects: [SignatureID] = SignatureRecipe.subjects.map {
        SignatureID(rawValue: $0.name)
    }
    /// For adaptation nights. It has no melody and means nothing.
    public static let control = SignatureID(rawValue: SignatureRecipe.control.name)

    static let sampleRates = 8_000.0...384_000

    /// One pass of the loop, one channel. It starts and ends in silence, no sample is louder than 1, and
    /// all sounds are equally loud. Nil for an unknown sound or a rate outside `sampleRates`.
    static func samples(for signature: SignatureID, sampleRate: Double) -> [Float]? {
        let recipes = SignatureRecipe.subjects + [SignatureRecipe.control]
        guard sampleRates.contains(sampleRate),
            let recipe = recipes.first(where: { $0.name == signature.rawValue })
        else { return nil }
        return SignatureSynth.render(recipe, sampleRate: sampleRate)
    }
}

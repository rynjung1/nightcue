import Foundation

/// One sine tone of a timbre.
struct Partial: Sendable {
    /// Its frequency, as a multiple of the note's.
    var ratio: Double
    var gain: Double
    /// Seconds until it has fallen to 37%. Infinite for a tone that is held.
    var decay: Double = .infinity
}

struct Timbre: Sendable {
    var partials: [Partial]
    /// Seconds from silence to full.
    var attack: Double
    /// Seconds from full to silence at the end of a note.
    var release: Double
    /// How far the pitch sways, as a share of the frequency, about five times a second.
    var vibrato = 0.0
}

struct Note: Sendable {
    /// Seconds from the start of the loop.
    var start: Double
    var length: Double
    /// In Hz.
    var frequency: Double
    /// The frequency to which the note glides, if it does.
    var glidesTo: Double?
    var gain = 1.0

    /// `key` counts semitones as MIDI does: 69 is 440 Hz.
    init(_ start: Double, _ length: Double, key: Double, to end: Double? = nil, gain: Double = 1) {
        self.start = start
        self.length = length
        frequency = Self.frequency(key)
        glidesTo = end.map(Self.frequency)
        self.gain = gain
    }

    private static func frequency(_ key: Double) -> Double { 440 * pow(2, (key - 69) / 12) }
}

/// A sound as data. Every note lies inside the loop.
struct SignatureRecipe: Sendable {
    var name: String
    var seconds: Double
    var timbre: Timbre
    var notes: [Note]
}

extension SignatureRecipe {
    static let subjects = [
        thumbPiano, bowl, flute, woodenSteps, slowChords, glidingHum, oneString, bellPairs,
    ]

    /// Three quick plucked notes up, then a rest.
    private static let thumbPiano = SignatureRecipe(
        name: "sig-01", seconds: 2.8,
        timbre: Timbre(
            partials: [
                Partial(ratio: 1, gain: 1, decay: 0.7), Partial(ratio: 2, gain: 0.35, decay: 0.35),
                Partial(ratio: 3.01, gain: 0.12, decay: 0.15),
            ], attack: 0.08, release: 0.3),
        notes: [
            Note(0.02, 1.2, key: 69), Note(0.32, 1.4, key: 73), Note(0.62, 2.1, key: 78),
        ])

    /// One long note of a singing bowl that slowly beats.
    private static let bowl = SignatureRecipe(
        name: "sig-02", seconds: 3.8,
        timbre: Timbre(
            partials: [
                Partial(ratio: 1, gain: 1, decay: 2.2),
                Partial(ratio: 1.006, gain: 0.7, decay: 2.2),
                Partial(ratio: 2.71, gain: 0.4, decay: 1.3),
                Partial(ratio: 2.722, gain: 0.3, decay: 1.3),
                Partial(ratio: 5.15, gain: 0.08, decay: 0.6),
            ], attack: 0.3, release: 1.2),
        notes: [Note(0.02, 3.76, key: 62)])

    /// Held notes that rock: long, short, long, short.
    private static let flute = SignatureRecipe(
        name: "sig-03", seconds: 3.4,
        timbre: Timbre(
            partials: [
                Partial(ratio: 1, gain: 1), Partial(ratio: 2, gain: 0.18),
                Partial(ratio: 3, gain: 0.06),
            ], attack: 0.14, release: 0.18, vibrato: 0.004),
        notes: [
            Note(0.02, 1.05, key: 74), Note(1, 0.55, key: 71), Note(1.68, 1.05, key: 74),
            Note(2.66, 0.7, key: 67),
        ])

    /// Five short, even notes of a wooden bar, downwards.
    private static let woodenSteps = SignatureRecipe(
        name: "sig-04", seconds: 2.2,
        timbre: Timbre(
            partials: [
                Partial(ratio: 1, gain: 1, decay: 0.2),
                Partial(ratio: 3.93, gain: 0.2, decay: 0.06),
            ], attack: 0.1, release: 0.12),
        notes: [
            Note(0.02, 0.5, key: 76), Note(0.4, 0.5, key: 74), Note(0.78, 0.5, key: 69),
            Note(1.16, 0.5, key: 66), Note(1.54, 0.6, key: 62),
        ])

    /// Two chords, each swelling and fading. They hardly overlap, because their notes would clash.
    private static let slowChords = SignatureRecipe(
        name: "sig-05", seconds: 4,
        timbre: Timbre(
            partials: [
                Partial(ratio: 1, gain: 1), Partial(ratio: 1.004, gain: 0.6),
                Partial(ratio: 2, gain: 0.3), Partial(ratio: 3, gain: 0.12),
            ], attack: 0.8, release: 0.8),
        notes: [
            Note(0.01, 2.1, key: 65), Note(0.01, 2.1, key: 72), Note(0.01, 2.1, key: 76),
            Note(1.88, 2.1, key: 64), Note(1.88, 2.1, key: 71), Note(1.88, 2.1, key: 74),
        ])

    /// A hum that slides down, and up again.
    private static let glidingHum = SignatureRecipe(
        name: "sig-06", seconds: 3.2,
        timbre: Timbre(
            partials: [
                Partial(ratio: 1, gain: 1),
                Partial(ratio: 2, gain: 0.5),
                Partial(ratio: 3, gain: 0.2),
                Partial(ratio: 4, gain: 0.05),
            ], attack: 0.25, release: 0.35),
        notes: [
            Note(0.02, 1.5, key: 70, to: 63), Note(1.62, 1.5, key: 63, to: 68),
        ])

    /// One string, always the same note: long, short, short, long.
    private static let oneString = SignatureRecipe(
        name: "sig-07", seconds: 3,
        timbre: Timbre(
            partials: (1...6).map {
                Partial(ratio: Double($0), gain: 1 / Double($0), decay: 0.6 / Double($0))
            }, attack: 0.09, release: 0.2),
        notes: [
            Note(0.02, 0.9, key: 68), Note(0.8, 0.35, key: 68, gain: 0.8),
            Note(1.06, 0.35, key: 68, gain: 0.8), Note(1.32, 1.6, key: 68),
        ])

    /// Three quick pairs of small bells, high.
    private static let bellPairs = SignatureRecipe(
        name: "sig-08", seconds: 3.6,
        timbre: Timbre(
            partials: [
                Partial(ratio: 1, gain: 1, decay: 0.45),
                Partial(ratio: 1.5, gain: 0.15, decay: 0.2),
            ], attack: 0.07, release: 0.2),
        notes: [
            Note(0.02, 0.9, key: 87), Note(0.18, 1, key: 82), Note(1.02, 0.9, key: 89),
            Note(1.18, 1, key: 80), Note(2.02, 0.9, key: 85), Note(2.18, 1.3, key: 78),
        ])

    /// Three equal swells of tones that belong to no chord: hollow, without a pitch to follow.
    /// Four semitones above the bowl, the sound most like it.
    static let control = SignatureRecipe(
        name: "sig-control", seconds: 3.6,
        timbre: Timbre(
            // Far enough apart not to sound rough.
            partials: [
                Partial(ratio: 1, gain: 1), Partial(ratio: 1.41, gain: 0.8),
                Partial(ratio: 1.93, gain: 0.6), Partial(ratio: 2.57, gain: 0.4),
                Partial(ratio: 3.39, gain: 0.25),
            ], attack: 0.5, release: 0.6),
        notes: [
            Note(0.01, 1.18, key: 66), Note(1.21, 1.18, key: 66), Note(2.41, 1.18, key: 66),
        ])
}

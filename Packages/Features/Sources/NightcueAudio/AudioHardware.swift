import Foundation

/// One output of the phone. `id` is only compared, never logged or stored.
struct AudioOutput: Hashable, Sendable {
    var type: String
    var id: String

    /// The phone's own speaker or receiver, which can't be unplugged.
    var isBuiltIn: Bool { type == "Speaker" || type == "Receiver" }

    /// Wired, Bluetooth A2DP, Bluetooth LE or USB. iOS can't tell a Bluetooth speaker from Bluetooth
    /// headphones. Whatever isn't on this list is refused, also a type that iOS adds one day.
    var isHeadphones: Bool { connection != nil }

    enum Connection { case wired, bluetooth, usb }

    /// How headphones are connected. Nil for everything that isn't on the list.
    var connection: Connection? {
        switch type {
        case "Headphones": .wired
        case "BluetoothA2DPOutput", "BluetoothLE": .bluetooth
        case "USBAudio": .usb
        default: nil
        }
    }
}

/// What the audio is used for. One use at a time.
enum AudioUse: Sendable {
    case study, hearingCheck, night
}

/// What the phone reports about its audio.
enum AudioNotice: Equatable, Sendable {
    /// The outputs may still be the same.
    case outputsMayHaveChanged
    /// An output is gone, for example unplugged headphones. Not necessarily one that a sound plays in.
    case outputIsGone
    case interruptionBegan
    case interruptionEnded
    /// The engine with this number stopped by itself.
    case engineHalted(Int)
    case servicesReset
}

/// Why the phone's audio didn't start.
enum PhoneAudioError: Error {
    /// The session for this use doesn't exist yet.
    case unsupportedUse
    /// There is no output that could play, or no active session.
    case noOutput
}

/// The only way to the audio session and the engine. Tests use a pretend one.
///
/// Every call but `observe` may block, for as long as iOS likes, so none of them belongs on the main thread.
/// Whoever must not wait for `outputs` asks on another thread, with a limit.
protocol AudioHardware: Sendable {
    /// Calls `handler` for every notice, on any thread.
    func observe(_ handler: @escaping @Sendable (AudioNotice) -> Void)
    func outputs() -> Set<AudioOutput>
    /// Whether another app plays, also one that mixes with ours.
    func isOtherAudioPlaying() -> Bool
    /// Sets up the session and activates it. Returns the sample rate of the output.
    func activate(_ use: AudioUse) throws -> Double
    /// Starts an engine that plays one sound. The caller gives every engine a number of its own, with which
    /// its halt is reported. `render` is called on the audio thread.
    func play(
        _ engine: Int, _ render: @escaping @Sendable (UnsafeMutableBufferPointer<Float>) -> Void
    ) throws
    /// Stops the engine and lets go of `render`. Fine if nothing plays.
    func halt()
    func deactivate()
}

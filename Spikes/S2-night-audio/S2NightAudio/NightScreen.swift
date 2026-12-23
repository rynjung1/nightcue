import SwiftUI

struct NightScreen: View {
    let controller: NightController
    @State private var noiseLevel = -40.0

    var body: some View {
        Form {
            Section("Output") {
                Text(
                    controller.outputTypes.isEmpty
                        ? "None" : controller.outputTypes.joined(separator: ", "))
            }
            if controller.isRunning {
                Section("Tonight") {
                    LabeledContent("Noise", value: noise)
                    LabeledContent("Microphone", value: controller.isRecording ? "On" : "No levels")
                }
                Button("End the night", role: .destructive) { controller.end() }
            } else {
                Section("Noise level") {
                    Slider(value: $noiseLevel, in: -70...NoiseLevel.highest, step: 1)
                    Text("\(Int(noiseLevel)) dBFS")
                }
                Button("Start") { Task { await controller.start(noiseLevel: noiseLevel) } }
            }
            if let message = controller.message { Text(message) }
            if controller.unsavedNights > 0 {
                Text("The end of an earlier night isn't saved yet. Keep the app open.")
                    .foregroundStyle(.red)
            }
            if controller.writingFails {
                Text("Tonight's file can't be written. Trying again.").foregroundStyle(.red)
            }
        }
    }

    private var noise: String {
        switch controller.noise {
        case .off: "Off"
        case .playing: "Playing"
        case .silenced(let cause): "Off for the night (\(cause))"
        }
    }
}

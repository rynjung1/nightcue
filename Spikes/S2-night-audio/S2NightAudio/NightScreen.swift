import SwiftUI

struct NightScreen: View {
    let controller: NightController
    @State private var noiseLevel = -40.0
    @State private var toneTime =
        Calendar.current.date(bySettingHour: 1, minute: 0, second: 0, of: .now) ?? .now

    var body: some View {
        Form {
            Section("Output") {
                Text(
                    controller.outputTypes.isEmpty
                        ? "None" : controller.outputTypes.joined(separator: ", "))
            }
            if !controller.isRunning { saved }
            if controller.isRunning {
                Section("Tonight") {
                    saved
                    LabeledContent("Noise", value: noise)
                    LabeledContent("Tones played", value: "\(controller.tonesPlayed)")
                    LabeledContent("Microphone", value: controller.isRecording ? "On" : "No levels")
                }
                Button("End the night", role: .destructive) { controller.end() }
            } else if controller.isChecking {
                Section("Hearing check") {
                    Text("Lie down as you will tonight. Tap as soon as you hear the tone.")
                    Button("I hear it") { controller.heard() }
                    Button("Cancel", role: .cancel) { controller.cancelCheck() }
                }
            } else {
                Section("Hearing check") {
                    if let result = controller.checkResult {
                        Text("Heard at \(Int(result.level.rounded())) dBFS")
                    }
                    if let nextStep = controller.nextStep {
                        Text(nextStep).font(.headline).foregroundStyle(.orange)
                    }
                    Button(controller.checkResult == nil ? "Start the check" : "Check again") {
                        Task { await controller.startCheck() }
                    }
                }
                Section("Noise level") {
                    Slider(value: $noiseLevel, in: -70...NoiseLevel.highest, step: 1)
                    Text("\(Int(noiseLevel)) dBFS")
                }
                Section("Tones, 10 minutes long") {
                    DatePicker("From", selection: $toneTime, displayedComponents: .hourAndMinute)
                }
                Button(NightController.startTitle) { start() }
                    .disabled(controller.checkResult == nil)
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

    private var saved: some View {
        Text(controller.saved.text).foregroundStyle(controller.saved.isWarning ? .red : .primary)
    }

    private func start() {
        let shown = Calendar.current.dateComponents([.hour, .minute], from: toneTime)
        let time = ToneTime(hour: shown.hour ?? 1, minute: shown.minute ?? 0)
        Task { await controller.start(noiseLevel: noiseLevel, toneTime: time) }
    }

    private var noise: String {
        switch controller.noise {
        case .off: "Off"
        case .playing: "Playing"
        case .silenced(let cause): "Off for the night (\(cause))"
        }
    }
}

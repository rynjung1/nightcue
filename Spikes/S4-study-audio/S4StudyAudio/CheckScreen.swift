import NightcueCore
import SwiftUI

/// The part of S4 for the hearing check.
struct CheckScreen: View {
    @Binding var sound: String
    @AppStorage("source") private var source = CheckSource.earbuds
    @State private var call = CallState.none
    @State private var kind = ComparisonKind.input
    private let check = S4.check

    var body: some View {
        @Bindable var comparison = S4.comparison
        VStack(spacing: 12) {
            if comparison.isRunning {
                Text(comparison.part.map { "Part \($0)" } ?? "Getting ready").font(
                    .largeTitle.bold())
                Text(
                    "Cover the top edge of the screen: the dot for the microphone would tell what changes."
                )
                .font(.caption)
            } else if comparison.isAsking {
                Text("What did you hear?").font(.title2.bold())
                ForEach(comparison.impressions.indices, id: \.self) { index in
                    Picker(
                        "Part \(index + 1) to \(index + 2)",
                        selection: $comparison.impressions[index]
                    ) {
                        ForEach(Impression.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                }
                Button("Save, and show the order") { comparison.save() }
            } else {
                choices
            }
            Button("Stop") { Task { await S4.stopAll() } }.bold()
        }
    }

    @ViewBuilder private var choices: some View {
        Text(check.message.isEmpty ? "No check yet" : check.message).font(.title2.bold())
        // Only here, never in the record.
        if let level = check.level { Text("\(CheckProbe.number(level, digits: 1)) dBFS") }
        HStack {
            Picker("Sound", selection: $sound) {
                ForEach(S4.sounds.map(\.rawValue), id: \.self) { Text($0) }
            }
            Picker("Source", selection: $source) {
                ForEach(CheckSource.allCases, id: \.self) { Text($0.rawValue) }
            }
        }
        Picker("Call", selection: $call) {
            ForEach(CallState.allCases, id: \.self) { Text($0.rawValue) }
        }
        .pickerStyle(.segmented)
        HStack {
            Button("Begin a check") { Task { await S4.beginCheck(source, call: call) } }
            Button("I hear it") { Task { await check.heard() } }.bold().disabled(!check.isRunning)
            Button("Cancel") { Task { await check.cancel() } }
        }
        HStack {
            Picker("Compare", selection: $kind) {
                ForEach(ComparisonKind.allCases, id: \.self) { Text($0.rawValue) }
            }
            Button("Compare") { Task { await S4.compare(kind) } }
        }
        if !S4.comparison.message.isEmpty { Text(S4.comparison.message).foregroundStyle(.red) }
        Button("Ask for the microphone") { Task { await S4.askForMicrophone() } }
            .disabled(check.isRunning)
    }
}

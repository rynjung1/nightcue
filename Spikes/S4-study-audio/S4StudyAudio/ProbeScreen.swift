import NightcueCore
import SwiftUI

struct ProbeScreen: View {
    @AppStorage(S4.soundKey) private var sound = S4.sounds.first?.rawValue ?? ""
    @AppStorage(S4.modeKey) private var mode = ListeningMode.overMusic
    @State private var isStudy = true
    private let probe = S4.probe
    private let record = S4.record

    var body: some View {
        VStack(spacing: 12) {
            Picker("Part", selection: $isStudy) {
                Text("Study sound").tag(true)
                Text("Hearing check").tag(false)
            }
            .pickerStyle(.segmented)
            if isStudy { study } else { CheckScreen(sound: $sound) }
            if record.hasTrouble { Text("Some rows are not in the file.").foregroundStyle(.red) }
            // The rows of iOS would tell what changes from part to part.
            if S4.comparison.isHidden {
                Spacer()
            } else {
                // A copy with the rows in it: an index could outlive a row that is deleted.
                List(Array(record.rows.enumerated().reversed()), id: \.offset) { row in
                    Text(row.element).font(.caption.monospaced())
                }
                .listStyle(.plain)
                Button("Delete the record", role: .destructive) { record.delete() }
            }
        }
        .buttonStyle(.bordered)
        .padding()
    }

    private var study: some View {
        VStack(spacing: 12) {
            Text(probe.isPlaying ? "Playing" : "Not playing").font(.title2.bold())
            if let error = probe.error { Text("The start failed: \(error)").foregroundStyle(.red) }
            HStack {
                Picker("Sound", selection: $sound) {
                    ForEach(S4.sounds.map(\.rawValue), id: \.self) { Text($0) }
                }
                Picker("Level", selection: $mode) {
                    Text("over music").tag(ListeningMode.overMusic)
                    Text("alone").tag(ListeningMode.alone)
                }
                .pickerStyle(.segmented)
            }
            HStack {
                Button("Start") { Task { try? await S4.start(from: "the button") } }
                Button("Start in 15 s") { S4.startLater() }
                Button("Stop") { Task { await S4.stopAll() } }.bold()
            }
            if probe.isCountingDown { Text("It starts in less than 15 s.") }
        }
    }
}

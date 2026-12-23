import SwiftUI

struct ProbeScreen: View {
    @AppStorage(S4.levelKey) private var level = -14
    private let record = S4.record

    var body: some View {
        VStack(spacing: 12) {
            Text("Never from the iPhone's own speaker, and for 10 minutes at most.")
                .font(.footnote)
            Picker("Level", selection: $level) {
                ForEach(S4.levels, id: \.self) { Text("\($0) dBFS") }
            }
            .pickerStyle(.segmented)
            ForEach(Mode.allCases, id: \.self) { mode in
                Button("Start: \(mode.rawValue)") {
                    Task { try? await S4.start(mode, from: "the button") }
                }
            }
            Button("Stop") { Task { await S4.probe.stop() } }
                .font(.title2.bold())
            if record.hasTrouble { Text("Some rows are not in the file.").foregroundStyle(.red) }
            // A copy with the rows in it: an index could outlive a row that is deleted.
            List(Array(record.rows.enumerated().reversed()), id: \.offset) { row in
                Text(row.element).font(.caption.monospaced())
            }
            .listStyle(.plain)
            Button("Delete the record", role: .destructive) { record.delete() }
        }
        .buttonStyle(.bordered)
        .padding()
    }
}

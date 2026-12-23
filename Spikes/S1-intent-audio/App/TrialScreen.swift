import S1Kit
import SwiftUI

struct TrialScreen: View {
    let log: EventLog
    let player: LoopPlayer
    @State private var asksToDelete = false
    @State private var deleteFailed = false

    var body: some View {
        VStack(spacing: 0) {
            Grid {
                GridRow {
                    Button("Start") { Task { await player.start(.button) } }
                    Button("Stop") {
                        log.add(.stopRequested(.button))
                        player.stop(.button)
                    }
                }
                GridRow {
                    Button("New trial") { log.add(.trialStarted) }
                    Button("Delete log", role: .destructive) { asksToDelete = true }
                }
            }
            .buttonStyle(.bordered)
            .padding()

            if log.unsaved > 0 { warning("\(log.unsaved) events not saved yet") }
            if log.couldNotRead { warning("Earlier events could not be read. Reopen the app.") }
            if deleteFailed { warning("The log could not be deleted.") }

            List(Trial.all(from: log.entries).reversed()) { trial in
                Section {
                    ForEach(Array(trial.rows.enumerated()), id: \.offset) { _, row in
                        RowView(row: row)
                    }
                } header: {
                    Text("Trial \(trial.id)")
                } footer: {
                    Text(String(format: "Longest gap in the beat: %.1f s", trial.longestGap))
                }
            }
        }
        .confirmationDialog("Delete every trial?", isPresented: $asksToDelete) {
            Button("Delete log", role: .destructive) {
                do {
                    try log.deleteAll()
                    deleteFailed = false
                } catch {
                    deleteFailed = true
                }
            }
        }
    }

    private func warning(_ text: String) -> some View {
        Text(text).foregroundStyle(.red).padding(.horizontal)
    }
}

private struct RowView: View {
    let row: Row

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(String(format: "%.1f", row.seconds))
                .monospacedDigit()
                .frame(width: 60, alignment: .trailing)
            Text(row.text)
                .foregroundStyle(row.isGap ? .red : .primary)
        }
        .font(.callout)
    }
}

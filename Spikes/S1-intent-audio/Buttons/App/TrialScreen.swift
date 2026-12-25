import AppIntents
import ButtonsKit
import SwiftUI

struct TrialScreen: View {
    @State private var notes: [Note] = []
    @State private var unsaved = 0
    @State private var clearFailed = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Button("Start", intent: TrialStart())
                        Button("Stop A", intent: TrialStopA())
                        Button("Stop B", intent: TrialStopB())
                    }
                    .buttonStyle(.bordered)
                } header: {
                    Text("First, here")
                } footer: {
                    Text(
                        "Put your headphones on and tap Start. You hear a soft beat, for a minute at most."
                    )
                }

                ForEach(Trials.all) { trials in
                    Section {
                        ForEach(trials.places, id: \.self) { place in
                            TickRow(title: place, key: "\(trials.id) \(place)")
                        }
                    } header: {
                        Text(trials.id)
                    } footer: {
                        Text(trials.how)
                    }
                }

                Section {
                    if unsaved > 0 { warning("\(unsaved) notes are not saved yet.") }
                    if clearFailed { warning("The notes could not be cleared.") }
                    if notes.isEmpty { Text("Nothing yet").foregroundStyle(.secondary) }
                    ForEach(Array(notes.enumerated().reversed()), id: \.offset) { _, note in
                        VStack(alignment: .leading) {
                            Text(note.time, format: .dateTime.hour().minute().second())
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Text(note.text).font(.callout)
                        }
                    }
                    Button("Clear notes", role: .destructive) {
                        Task {
                            do {
                                try await NoteLog.shared.clear()
                                clearFailed = false
                            } catch { clearFailed = true }
                            await read()
                        }
                    }
                } header: {
                    Text("Notes of the app")
                } footer: {
                    Text(
                        "What ran in the extension is not here. The widget on the Home Screen shows that."
                    )
                }
            }
            .navigationTitle("Button trials")
        }
        .task {
            // An action can add a note at any time.
            while !Task.isCancelled {
                await read()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func read() async {
        notes = await NoteLog.shared.all()
        unsaved = await NoteLog.shared.unsaved
    }

    private func warning(_ text: String) -> some View {
        Text(text).foregroundStyle(.red)
    }
}

/// The trials with the phone or the app in one state.
private struct Trials: Identifiable {
    let id: String
    let how: String
    var places = ["From the widget", "From Control Center", "From an automation"]

    static let all = [
        Trials(
            id: "1. App closed",
            how: """
                Close this app in the app switcher before every tap. Use Start, Stop A and Stop B, \
                one at a time. The notes keep the time, so you can read them at the end.
                """),
        Trials(
            id: "2. App in the background",
            how: """
                Open this app, then go to the Home Screen. Start, listen, Stop A. Start again, \
                listen, Stop B. Does the beat stop each time?
                """),
        Trials(
            id: "3. Phone locked",
            how: """
                Lock the phone and wait half a minute. Then the same as in 2, with the widget on \
                the Lock Screen. Write down if the phone asks for Face ID.
                """),
    ]
}

private struct TickRow: View {
    let title: String
    @AppStorage private var isDone: Bool

    init(title: String, key: String) {
        self.title = title
        _isDone = AppStorage(wrappedValue: false, key)
    }

    var body: some View { Toggle(title, isOn: $isDone) }
}

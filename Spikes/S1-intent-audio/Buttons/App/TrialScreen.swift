import ButtonsKit
import SwiftUI

/// One step of the checklist at a time.
struct TrialScreen: View {
    @State private var notes: [Note] = []
    @State private var unsaved = 0

    var body: some View {
        let checklist = Checklist(notes: notes)
        NavigationStack {
            List {
                if unsaved > 0 { Warning(text: "\(unsaved) notes are not saved yet.") }
                if let step = checklist.step {
                    StepSections(step: step, checklist: checklist, add: add)
                } else {
                    Text("All steps are done.")
                }
                Section {
                    NavigationLink("Answers and notes") {
                        NotesScreen(notes: notes) { await read() }
                    }
                }
            }
            // A new step begins at its top, and so does one that is done again.
            .id([checklist.number, checklist.tries])
            .navigationTitle(
                checklist.step == nil
                    ? "Done" : "Step \(checklist.number + 1) of \(Step.all.count)"
            )
            .navigationBarTitleDisplayMode(.inline)
        }
        .task {
            // An action can add a note at any time.
            while !Task.isCancelled {
                await read()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func add(_ events: [Checklist.Event]) async {
        for event in events { await NoteLog.shared.add(event) }
        await read()
    }

    private func read() async {
        notes = await NoteLog.shared.all()
        unsaved = await NoteLog.shared.unsaved
    }
}

private struct Warning: View {
    let text: String
    var body: some View { Text(text).foregroundStyle(.red) }
}

private struct StepSections: View {
    let step: Step
    let checklist: Checklist
    let add: ([Checklist.Event]) async -> Void

    var body: some View {
        Section {
            ForEach(Array(step.what.enumerated()), id: \.offset) { index, text in
                Text("\(index + 1).  \(text)")
            }
            if let hear = step.hear {
                Text("What you should hear: \(hear)").foregroundStyle(.secondary)
            }
            if step.needsBeat {
                Button("Start the beat") {
                    Task {
                        await Beat.start()
                        await add([])
                    }
                }
            }
            button("Stop the beat", [])
            if let line = checklist.lastButton { LineView(line: line) }
        } header: {
            Text(step.title).font(.headline).textCase(nil)
        } footer: {
            if step.id != Step.all.last?.id { Text(Checklist.stoppingEarly) }
        }

        if step.question.answers == ["Done"] {
            Section {
                button("Done", [.answered(step: step.id, "Done"), .next(step: step.id)])
            }
        } else if let answer = checklist.answer {
            Section("Your answer") {
                Text(answer).bold()
                if step.isLocked {
                    choice(
                        "Did the phone ask to unlock?", Checklist.unlockAnswers,
                        checklist.unlockAnswer
                    ) { .askedToUnlock(step: step.id, $0) }
                }
            }
            result
        } else {
            Section("What happened?") {
                ForEach(step.question.answers, id: \.self) { answer in
                    button(answer, [.answered(step: step.id, answer)])
                }
            }
        }
    }

    @ViewBuilder private var result: some View {
        Section("What the app noted") {
            // Before the question about the widget, which is no use then.
            if let problem = checklist.problem { Warning(text: problem) }
            ForEach(checklist.noted) { LineView(line: $0) }
            if let question = checklist.widgetQuestion {
                choice(question, Checklist.widgetAnswers, checklist.widgetAnswer) {
                    .widgetSays(step: step.id, $0)
                }
            }
        }
        Section {
            if checklist.isComplete { button("Next step", [.next(step: step.id)]) }
            button("Do this step again", [.again(step: step.id)])
        }
    }

    /// Answers end the beat, so that none goes on into the next step.
    private func button(_ title: String, _ events: [Checklist.Event]) -> some View {
        Button(title) {
            Task {
                await Beat.stop()
                await add(events)
            }
        }
    }

    @ViewBuilder private func choice(
        _ title: String, _ answers: [String], _ chosen: String?,
        _ event: @escaping (String) -> Checklist.Event
    ) -> some View {
        Text(title)
        if let chosen {
            Text(chosen).bold()
        } else {
            ForEach(answers, id: \.self) { button($0, [event($0)]) }
        }
    }
}

private struct LineView: View {
    let line: Line

    var body: some View {
        VStack(alignment: .leading) {
            Text(line.time, format: .dateTime.hour().minute().second())
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            Text(line.text).font(.callout)
        }
    }
}

private struct NotesScreen: View {
    let notes: [Note]
    let read: () async -> Void
    @State private var clearFailed = false

    var body: some View {
        List {
            if clearFailed { Warning(text: "The notes could not be cleared.") }
            Section {
                ForEach(Line.all(from: notes).reversed()) { LineView(line: $0) }
            } footer: {
                Text("What ran in the extension is not here. The widget shows that.")
            }
            Section {
                Button("Clear notes", role: .destructive) {
                    Task {
                        do {
                            try await NoteLog.shared.clear()
                            clearFailed = false
                        } catch { clearFailed = true }
                        await read()
                    }
                }
            } footer: {
                Text("This clears your answers too, and begins again with step 1.")
            }
        }
        .navigationTitle("Answers and notes")
    }
}

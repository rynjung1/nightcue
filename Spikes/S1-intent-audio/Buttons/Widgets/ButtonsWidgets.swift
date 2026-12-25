import AppIntents
import ButtonsKit
import SwiftUI
import WidgetKit

@main
struct ButtonsWidgets: WidgetBundle {
    var body: some Widget {
        HomeWidget()
        LockWidget()
        StartControl()
        StopAControl()
        StopBControl()
    }
}

/// The notes of the extension, as they are now.
private struct NotesEntry: TimelineEntry {
    let date: Date
    let notes: [Note]
    /// They are gone once iOS ends the extension.
    var unsaved = 0
}

private struct NotesProvider: TimelineProvider {
    func placeholder(in context: Context) -> NotesEntry { NotesEntry(date: .now, notes: []) }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (NotesEntry) -> Void) {
        Task { completion(await entry()) }
    }
    func getTimeline(
        in context: Context, completion: @escaping @Sendable (Timeline<NotesEntry>) -> Void
    ) {
        // iOS asks again after a button of the widget, and each action in the extension asks for it.
        Task { completion(Timeline(entries: [await entry()], policy: .never)) }
    }

    private func entry() async -> NotesEntry {
        NotesEntry(
            date: .now, notes: await NoteLog.shared.all(), unsaved: await NoteLog.shared.unsaved)
    }
}

private struct ActionButtons: View {
    var body: some View {
        HStack {
            Button("Start", intent: TrialStart())
            Button("Stop A", intent: TrialStopA())
            Button("Stop B", intent: TrialStopB())
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
}

private struct HomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Home", provider: NotesProvider()) { entry in
            HomeView(entry: entry).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Trial buttons")
        .description("Start and stop, and what ran in the extension.")
        .supportedFamilies([.systemLarge])
    }
}

private struct HomeView: View {
    let entry: NotesEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ActionButtons()
            HStack {
                Text(entry.unsaved > 0 ? "Not saved, write it down:" : "Ran in the extension:")
                    .font(.caption.bold())
                Spacer()
                Text("Drawn \(entry.date, format: .dateTime.hour().minute().second())")
                    .font(.caption2)
            }
            let lines = Line.all(from: entry.notes).suffix(10)
            if lines.isEmpty { Text("Nothing yet").font(.caption2) }
            ForEach(lines.reversed()) { line in
                Text("\(line.time, format: .dateTime.hour().minute().second()) \(line.text)")
                    .font(.system(size: 10))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct LockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Lock", provider: NotesProvider()) { _ in
            ActionButtons().containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Trial buttons")
        .description("Start and stop.")
        .supportedFamilies([.accessoryRectangular])
    }
}

private struct StartControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "StartControl") {
            ControlWidgetButton(action: TrialStart()) { Label("Start", systemImage: "play") }
        }
        .displayName("Trial Start")
    }
}

private struct StopAControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "StopAControl") {
            ControlWidgetButton(action: TrialStopA()) {
                Label("Stop A", systemImage: "a.circle")
            }
        }
        .displayName("Trial Stop A")
    }
}

private struct StopBControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "StopBControl") {
            ControlWidgetButton(action: TrialStopB()) {
                Label("Stop B", systemImage: "b.circle")
            }
        }
        .displayName("Trial Stop B")
    }
}

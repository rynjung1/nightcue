import SwiftUI
import WidgetKit

/// The widget extension. It hosts a placeholder until NightcueSessions provides the real widgets.
@main
struct NightcueWidgets: WidgetBundle {
    var body: some Widget {
        PlaceholderWidget()
    }
}

private struct PlaceholderWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Placeholder", provider: PlaceholderProvider()) { _ in
            Text("Nightcue")
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Nightcue")
        .supportedFamilies([.systemSmall])
    }
}

private struct PlaceholderEntry: TimelineEntry {
    let date: Date
}

private struct PlaceholderProvider: TimelineProvider {
    func placeholder(in context: Context) -> PlaceholderEntry {
        PlaceholderEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (PlaceholderEntry) -> Void) {
        completion(PlaceholderEntry(date: .now))
    }

    func getTimeline(
        in context: Context, completion: @escaping (Timeline<PlaceholderEntry>) -> Void
    ) {
        completion(Timeline(entries: [PlaceholderEntry(date: .now)], policy: .never))
    }
}

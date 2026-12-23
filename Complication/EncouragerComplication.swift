import SwiftUI
import WidgetKit

/// A complication on the active watch face also matters for background
/// budget: Apple documents four background updates an hour for apps
/// with an active complication. This one is deliberately simple.
struct EncouragerEntry: TimelineEntry {
    let date: Date
    let state: ComplicationState?
}

struct EncouragerProvider: TimelineProvider {
    func placeholder(in context: Context) -> EncouragerEntry { EncouragerEntry(date: Date(), state: nil) }
    func getSnapshot(in context: Context, completion: @escaping (EncouragerEntry) -> Void) {
        completion(EncouragerEntry(date: Date(), state: ComplicationState.load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<EncouragerEntry>) -> Void) {
        // Redraw at least every 15 minutes so heart-rate age and next
        // times never look fresher than they are; the Watch app also
        // reloads timelines whenever it publishes new state.
        let next = Date().addingTimeInterval(15 * 60)
        completion(Timeline(entries: [EncouragerEntry(date: Date(),
                                                      state: ComplicationState.load())],
                            policy: .after(next)))
    }
}

struct EncouragerComplicationView: View {
    var entry: EncouragerEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Label(entry.state?.heartText ?? "Bonitor", systemImage: "heart.fill")
                    .font(.headline)
                Text(entry.state?.nextText
                     ?? "Heart every 30, encouragement every 20")
                    .font(.caption)
            }
            .accessibilityLabel(entry.state?.spokenDescription
                ?? "Bonitor. Heart rate every 30 minutes, encouragement every 20 minutes. Double tap to open.")
        case .accessoryCircular:
            VStack {
                Image(systemName: "heart.fill")
                if let bpm = entry.state?.heartRateBPM {
                    Text("\(Int(bpm.rounded()))").font(.caption2)
                }
            }
            .accessibilityLabel(entry.state?.spokenDescription ?? "Bonitor")
        default:
            Image(systemName: "heart.fill")
                .accessibilityLabel(entry.state?.spokenDescription ?? "Bonitor")
        }
    }
}

@main
struct EncouragerComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WristEncouragerComplication",
                            provider: EncouragerProvider()) { entry in
            EncouragerComplicationView(entry: entry)
        }
        .configurationDisplayName("Bonitor")
        .description("Bonitor, the body monitor and encourager. Heart-rate and encouragement notifier")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryCorner])
    }
}

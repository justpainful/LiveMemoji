#if TRIAL
import SwiftUI
import WidgetKit

// The made widget with one thing changed in each, to see which one the Home Screen refuses. Never in a real build.

struct StillTurns: TimelineProvider {
    func placeholder(in context: Context) -> MineEntry { MineEntry(date: .now) }
    private var now: MineEntry { MineEntry(date: .now, custom: Custom.all().last { $0.size == .small }, life: Life.read() ?? Life()) }
    func getSnapshot(in context: Context, completion: @escaping (MineEntry) -> Void) { completion(now) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<MineEntry>) -> Void) { completion(Timeline(entries: [now], policy: .never)) }
}

/// The same view, without the settings.
struct TrialStill: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "t-still", provider: StillTurns()) { MineView(entry: $0) }
            .configurationDisplayName("T still").supportedFamilies([.systemSmall])
    }
}

/// The settings, with only words in it.
struct TrialWords: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "t-words", intent: PickCustom.self, provider: MineTurns()) { entry in
            Text(entry.custom?.words ?? "none").containerBackground(Color.orange, for: .widget)
        }
        .configurationDisplayName("T words").supportedFamilies([.systemSmall])
    }
}

/// The settings and the parts, without the named space.
struct TrialPlain: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "t-plain", intent: PickCustom.self, provider: MineTurns()) { entry in
            GeometryReader { box in
                ZStack {
                    if let custom = entry.custom {
                        FaceImage(name: Pose.calm.file).frame(width: 90, height: 90).position(x: box.size.width * custom.faceX, y: box.size.height * custom.faceY)
                        Text(custom.words).position(x: box.size.width * custom.wordsX, y: box.size.height * custom.wordsY)
                    }
                }
            }
            .containerBackground(Color.orange, for: .widget)
        }
        .configurationDisplayName("T plain").supportedFamilies([.systemSmall])
    }
}
#endif

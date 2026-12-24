import SwiftUI
import WidgetKit

@main
struct AlikeWidgets: WidgetBundle {
    var body: some Widget {
        MineWidget()
        #if TRIAL
        TrialStill()
        TrialWords()
        TrialPlain()
        #endif
        FaceWidget()
        NextWidget()
        DayWidget()
        MoodWidget()
        SleepWidget()
    }
}

struct Turns: TimelineProvider {
    func placeholder(in context: Context) -> Snapshot { Snapshot(date: .now, life: Life()) }
    func getSnapshot(in context: Context, completion: @escaping (Snapshot) -> Void) { completion(.now()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Snapshot>) -> Void) {
        Shared.save(Data("\(Date.now.timeIntervalSince1970)".utf8), as: "widget-read")          // the app shows that the widgets reach it
        let now = Snapshot.now()
        completion(Timeline(entries: now.life.turns(after: now.date).prefix(14).map { Snapshot(date: $0, life: now.life, ready: now.ready) },
                            policy: now.ready ? .atEnd : .after(.now + 900)))
    }
}

private extension View {
    func arabic() -> some View { environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "ar")) }
}

struct FaceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "face", provider: Turns()) { FaceView(entry: $0).arabic() }
            .configurationDisplayName("وجهي")
            .description("ميموجيك دايم قدامك، ويتغير مع يومك.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular])
    }
}

private struct FaceView: View {
    @Environment(\.widgetFamily) private var family
    var entry: Snapshot
    var body: some View {
        switch family {
        case .accessoryCircular:
            FaceImage(name: entry.face).containerBackground(for: .widget) { AccessoryWidgetBackground() }
        case .systemMedium:
            HStack(spacing: 14) {
                FaceCard(entry: entry).frame(maxWidth: 130)
                if entry.ready { Text(entry.life.words(entry.date)).font(.headline).lineLimit(4).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading) }
            }
            .containerBackground(Color.sky, for: .widget)
        default:
            FaceCard(entry: entry).containerBackground(Color.sky, for: .widget)
        }
    }
}

struct NextWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "next", provider: Turns()) { NextView(entry: $0).arabic() }
            .configurationDisplayName("الجاي")
            .description("حصتك الجاية أو اختبارك، ومعها وجهك.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

private struct NextView: View {
    @Environment(\.widgetFamily) private var family
    var entry: Snapshot
    var body: some View {
        let h = entry.life.headline(entry.date)
        switch family {
        case .accessoryInline:
            Text("\(h.big)، \(h.bottom)").containerBackground(.clear, for: .widget)
        case .accessoryRectangular:
            HStack(spacing: 8) {
                FaceImage(name: entry.face).frame(width: 44)
                VStack(alignment: .leading, spacing: 0) {
                    Text(h.top).font(.caption)
                    Text(h.big).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                    Text(h.bottom).font(.caption)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .containerBackground(.clear, for: .widget)
        default:
            Group { if entry.ready { NextCard(entry: entry, wide: family == .systemMedium) } else { NotYet().foregroundStyle(.white) } }
                .containerBackground(Color.hero, for: .widget)
        }
    }
}

struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "day", provider: Turns()) { entry in
            Group { if entry.ready { DayCard(entry: entry) } else { NotYet() } }.arabic().containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("يومي")
        .description("كل حصص يومك بأوقاتها.")
        .supportedFamilies([.systemLarge])
    }
}

struct MoodWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "mood", provider: Turns()) { entry in
            Group { if entry.ready { MoodCard(entry: entry) } else { NotYet() } }.arabic().containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("مزاجي")
        .description("سجل مزاجك من الشاشة الرئيسية بلمسة.")
        .supportedFamilies([.systemMedium])
    }
}

struct SleepWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "sleep", provider: Turns()) { entry in
            Group { if entry.ready { SleepCard(entry: entry) } else { NotYet() } }.arabic().containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("نومي")
        .description("متى تنام، ومتى أول حصة بكرا.")
        .supportedFamilies([.systemSmall])
    }
}

import SwiftUI
import WidgetKit

/// The widgets the owner made in the app. Until one is chosen, it shows the newest made for that size.
struct MineWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "mine", intent: PickCustom.self, provider: MineTurns()) { MineView(entry: $0) }
            .configurationDisplayName("ودجتي")
            .description("اللي سويته بنفسك: لونك أو صورتك، ووجهك، وكلامك.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
            .contentMarginsDisabled()
            .containerBackgroundRemovable(false)
    }
}

struct MineEntry: TimelineEntry {
    var date: Date
    var custom: Custom?
    var life = Life()
}

struct MineTurns: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> MineEntry { MineEntry(date: .now) }
    func snapshot(for intent: PickCustom, in context: Context) async -> MineEntry { Shared.note("mine snapshot \(context.family)"); return entry(intent, context) }
    func timeline(for intent: PickCustom, in context: Context) async -> Timeline<MineEntry> {
        let now = entry(intent, context)
        Shared.note("mine timeline \(context.family) \(now.custom?.title ?? "none") of \(Custom.all().count)")
        guard let custom = now.custom else { return Timeline(entries: [now], policy: .after(.now + 900)) }
        guard custom.who == .day || custom.wordsFromDay else { return Timeline(entries: [now], policy: .never) }
        return Timeline(entries: now.life.turns(after: now.date).prefix(14).map { MineEntry(date: $0, custom: custom, life: now.life) }, policy: .atEnd)
    }
    private func entry(_ intent: PickCustom, _ context: Context) -> MineEntry {
        let all = Custom.all(), size: Custom.Size = context.family == .systemSmall ? .small : context.family == .systemLarge ? .large : .medium
        let one = all.first { $0.id.uuidString == intent.which?.id } ?? all.last { $0.size == size } ?? all.last
        return MineEntry(date: .now, custom: one, life: Life.read() ?? Life())
    }
}

private struct MineView: View {
    var entry: MineEntry
    var body: some View {
        let _ = Shared.note("mine view \(entry.custom?.title ?? "none")")
        if let custom = entry.custom {
            CustomFront(custom: custom,
                        face: custom.who == .move ? Kept.image(custom.faceFile) : Kept.image(Snapshot(date: entry.date, life: entry.life).face) ?? Kept.image(Pose.calm.file),
                        words: custom.wordsFromDay ? entry.life.words(entry.date) : custom.words)
                .environment(\.locale, Locale(identifier: "ar"))
                .containerBackground(for: .widget) { CustomBack(custom: custom, photo: custom.photo ? Kept.image(custom.photoFile) : nil) }
        } else {
            VStack(spacing: 8) {
                Image(systemName: "plus.square.dashed").font(.largeTitle)
                Text("سو ودجتك في Alike").font(.headline)
            }
            .multilineTextAlignment(.center).padding()
            .containerBackground(Color.sky, for: .widget)
        }
    }
}

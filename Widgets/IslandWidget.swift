import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// The island and the lock screen card: the day with its next lesson, a study round, an episode about to start, or an important notice.
struct IslandWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: IslandAttributes.self) { context in
            lock(context)
                .environment(\.layoutDirection, .rightToLeft)
                .activityBackgroundTint(Color.black.opacity(0.35))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let colour = Color(hex: context.attributes.colour), state = context.state, day = context.attributes.kind == .day
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { IslandFace(name: state.face, picture: state.picture).frame(width: 56, height: 56).padding(.leading, 4) }
                DynamicIslandExpandedRegion(.trailing) {
                    if let until = state.until, until > .now {
                        Text(timerInterval: Date.now...until, countsDown: true).font(.title3.monospacedDigit().weight(.semibold)).foregroundStyle(colour).frame(width: 72)
                    } else if day {
                        Image(systemName: state.exam ? "exclamationmark.circle.fill" : symbol(for: state.title)).font(.title2).foregroundStyle(colour).padding(.trailing, 6)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        if !state.top.isEmpty { Text(state.top).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                        Text(state.title).font(.headline).lineLimit(1)
                        Text(state.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if state.rounds > 0 {
                        HStack(spacing: 5) {
                            ForEach(0..<state.rounds, id: \.self) { i in Capsule().fill(i < state.round ? colour : colour.opacity(0.25)).frame(height: 5) }
                        }
                        .padding(.horizontal, 8)
                    } else if day {
                        buttons(colour)
                    }
                }
            } compactLeading: {
                IslandFace(name: state.face, picture: state.picture).frame(width: 22, height: 22)
                    .padding(.leading, 5)                                       // clear of the island's round end
            } compactTrailing: {
                if context.attributes.kind == .study && context.isStale {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(colour).padding(.trailing, 5)
                } else if let until = state.until, until > .now {
                    Text(timerInterval: Date.now...until, countsDown: true).font(.subheadline.monospacedDigit().weight(.semibold)).foregroundStyle(colour)
                        .frame(width: 42, alignment: .trailing).padding(.trailing, 5)
                } else if day {
                    HStack(spacing: 4) {                                          // the middle is the camera, so the time sits beside the symbol
                        Image(systemName: state.exam ? "exclamationmark.circle.fill" : symbol(for: state.title))
                        Text(state.short).font(.subheadline.monospacedDigit().weight(.semibold))
                    }
                    .foregroundStyle(colour)
                    .padding(.trailing, 5)
                } else {
                    Image(systemName: "sparkles").foregroundStyle(colour).padding(.trailing, 5)
                }
            } minimal: {
                IslandFace(name: state.face, picture: state.picture).frame(width: 20, height: 20)
            }
            .keylineTint(colour)
        }
    }

    /// Two buttons right on the island: the mood changes there and then; the panel opens the app.
    private func buttons(_ colour: Color) -> some View {
        HStack(spacing: 10) {
            Button(intent: NextMoodIntent()) { Label("غير مزاجي", systemImage: "theatermasks.fill").frame(maxWidth: .infinity) }
                .tint(colour)
            Button(intent: OpenAlikeIntent(.panel)) { Label("قل له", systemImage: "sparkles").frame(maxWidth: .infinity) }
                .tint(.white.opacity(0.25))
        }
        .font(.caption.weight(.semibold))
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
    }

    @ViewBuilder private func lock(_ context: ActivityViewContext<IslandAttributes>) -> some View {
        let state = context.state, colour = Color(hex: context.attributes.colour)
        switch context.attributes.kind {
        case .study where context.isStale || (state.until.map { $0 <= .now } ?? false):
            HStack(spacing: 14) {
                IslandFace(name: Pose.happy.file).frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text("خلصت الجلسة 🎉").font(.headline)
                    Text("افتح Alike وكمل الجاية").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(16)
        case .study:
            HStack(spacing: 14) {
                IslandFace(name: state.face, picture: state.picture).frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text(state.title).font(.headline)
                    Text(state.detail).font(.subheadline).foregroundStyle(.secondary)
                    if state.rounds > 0 {
                        HStack(spacing: 4) {
                            ForEach(0..<state.rounds, id: \.self) { i in Capsule().fill(i < state.round ? colour : .white.opacity(0.2)).frame(height: 5) }
                        }
                    }
                }
                Spacer(minLength: 0)
                if let until = state.until, until > .now {
                    Text(timerInterval: Date.now...until, countsDown: true).font(.title.monospacedDigit().weight(.bold)).foregroundStyle(colour).frame(width: 96)
                }
            }
            .foregroundStyle(.white)
            .padding(16)
        case .day where state.exam:
            PriorityCard(title: state.title, detail: "\(state.top)، \(state.detail)", face: state.face, picture: state.picture, until: nil, tag: "اختبار جاي")
                .padding(6)
        case .day:
            VStack(spacing: 10) {
                HStack(spacing: 14) {
                    IslandFace(name: state.face, picture: state.picture).frame(width: 60, height: 60)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.top).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(state.title).font(.title3.weight(.bold))
                        Text(state.detail).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: symbol(for: state.title)).font(.title).foregroundStyle(colour)
                }
                buttons(colour)
            }
            .foregroundStyle(.white)
            .padding(14)
        case .episode, .notice:
            PriorityCard(title: state.title, detail: state.detail, face: state.face, picture: state.picture, until: state.until, tag: context.attributes.kind == .episode ? "قبل الحلقة" : "مهم الحين")
                .padding(6)
        }
    }
}

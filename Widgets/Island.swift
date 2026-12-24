import ActivityKit
import SwiftUI
import WidgetKit

/// The island and the lock screen card for a study round, an episode about to start, or an important notice.
struct IslandWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: IslandAttributes.self) { context in
            lock(context)
                .environment(\.layoutDirection, .rightToLeft)
                .activityBackgroundTint(Color.black.opacity(0.35))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let colour = Color(hex: context.attributes.colour), state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { FaceImage(name: state.face).frame(width: 52, height: 52) }
                DynamicIslandExpandedRegion(.trailing) {
                    if let until = state.until, until > .now {
                        Text(timerInterval: Date.now...until, countsDown: true).font(.title3.monospacedDigit().weight(.semibold)).foregroundStyle(colour).frame(width: 70)
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(state.title).font(.headline)
                        Text(state.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if state.rounds > 0 {
                        HStack(spacing: 5) {
                            ForEach(0..<state.rounds, id: \.self) { i in Capsule().fill(i < state.round ? colour : colour.opacity(0.25)).frame(height: 5) }
                        }
                        .padding(.horizontal, 8)
                    }
                }
            } compactLeading: {
                FaceImage(name: state.face).frame(width: 24, height: 24)
            } compactTrailing: {
                if let until = state.until, until > .now {
                    Text(timerInterval: Date.now...until, countsDown: true).monospacedDigit().foregroundStyle(colour).frame(width: 44)
                } else {
                    Image(systemName: "sparkles").foregroundStyle(colour)
                }
            } minimal: {
                FaceImage(name: state.face).frame(width: 22, height: 22)
            }
            .keylineTint(colour)
        }
    }

    @ViewBuilder private func lock(_ context: ActivityViewContext<IslandAttributes>) -> some View {
        let state = context.state
        switch context.attributes.kind {
        case .study:
            HStack(spacing: 14) {
                FaceImage(name: state.face).frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text(state.title).font(.headline)
                    Text(state.detail).font(.subheadline).foregroundStyle(.secondary)
                    if state.rounds > 0 {
                        HStack(spacing: 4) {
                            ForEach(0..<state.rounds, id: \.self) { i in Capsule().fill(i < state.round ? Color(hex: context.attributes.colour) : .white.opacity(0.2)).frame(height: 5) }
                        }
                    }
                }
                Spacer(minLength: 0)
                if let until = state.until, until > .now {
                    Text(timerInterval: Date.now...until, countsDown: true).font(.title.monospacedDigit().weight(.bold)).foregroundStyle(Color(hex: context.attributes.colour)).frame(width: 96)
                }
            }
            .foregroundStyle(.white)
            .padding(16)
        case .episode, .notice:
            PriorityCard(title: state.title, detail: state.detail, face: state.face, until: state.until, tag: context.attributes.kind == .episode ? "قبل الحلقة" : "مهم الحين")
                .padding(6)
        }
    }
}

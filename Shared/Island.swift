import ActivityKit
import SwiftUI

/// What the island and the lock screen show while something is going on: a study round, an episode about to start, or an important notice.
struct IslandAttributes: ActivityAttributes {
    enum Kind: String, Codable, Hashable { case study, episode, notice }

    struct ContentState: Codable, Hashable {
        var title: String
        var detail: String
        /// The end of the round, or the start of the episode, for the counting clock.
        var until: Date?
        var round = 0
        var rounds = 0
        /// The face picture kept by the app, by its file name.
        var face = Pose.calm.file
    }

    var kind: Kind
    /// The colour of the glow, as a hex number.
    var colour = 0x30D158
}

/// The glass card with the moving glow round its edge, titled like Apple's own important notifications.
struct PriorityCard: View {
    var title: String
    var detail: String
    var face: String
    var until: Date?
    var tag = "مهم الحين"
    var glow: [Color] = [Color(hex: 0x4FB0FF), Color(hex: 0x6F8BFF), Color(hex: 0xB48CFF), Color(hex: 0xFF8FD0), Color(hex: 0x4FB0FF)]
    /// Turned by the app; the lock screen keeps it still.
    var turn = 0.0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Image(systemName: "sparkles").font(.system(size: 17, weight: .semibold)).symbolRenderingMode(.hierarchical)
                Text(verbatim: "Priority Notifications").font(.system(size: 16, weight: .semibold))
                Spacer(minLength: 0)
            }
            .environment(\.layoutDirection, .leftToRight)
            .padding(.horizontal, 16).padding(.top, 13).padding(.bottom, 11)
            Rectangle().fill(.white.opacity(0.25)).frame(height: 0.5)
            HStack(spacing: 12) {
                FaceImage(name: face).frame(width: 48, height: 48)
                    .background(LinearGradient(colors: [Color(hex: 0x1F2B4D), Color(hex: 0x0D1224)], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text(tag).font(.caption.weight(.semibold)).foregroundStyle(Color(hex: 0xBED7FF))
                    Text(title).font(.headline)
                    if let until, until > .now {
                        Text(timerInterval: Date.now...until, countsDown: true).font(.subheadline.monospacedDigit()).foregroundStyle(.white.opacity(0.85))
                    } else {
                        Text(detail).font(.subheadline).foregroundStyle(.white.opacity(0.88)).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
        }
        .foregroundStyle(.white)
        .background {
            RoundedRectangle(cornerRadius: 24).fill(LinearGradient(colors: [.white.opacity(0.13), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: 24).strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 24).strokeBorder(AngularGradient(colors: glow, center: .center, angle: .degrees(turn)), lineWidth: 2.2)
                .background(RoundedRectangle(cornerRadius: 24).strokeBorder(AngularGradient(colors: glow, center: .center, angle: .degrees(turn)), lineWidth: 8).blur(radius: 9).opacity(0.75))
        }
    }
}

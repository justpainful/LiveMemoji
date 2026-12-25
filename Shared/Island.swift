import ActivityKit
import AppIntents
import ImageIO
import SwiftUI
import UIKit
import WidgetKit

/// What the island and the lock screen show while something is going on: a study round, an episode about to start, or an important notice.
struct IslandAttributes: ActivityAttributes {
    enum Kind: String, Codable, Hashable { case study, episode, notice, day }

    struct ContentState: Codable, Hashable {
        var title: String
        var detail: String
        /// The end of the round, or the start of the episode, for the counting clock.
        var until: Date?
        var round = 0
        var rounds = 0
        /// The face picture kept by the app, by its file name.
        var face = Pose.calm.file
        /// For the day: a line above the title, and whether it is about an exam.
        var top = ""
        var exam = false
        /// The time of the next change, short, for the small island: 7:15
        var short = ""
        /// A tiny copy of the face carried inside the activity itself, since the island cannot always reach the kept pictures.
        var picture: Data?

        /// The same, with the face picture put in. ActivityKit allows 4 KB in all, so it is small and a JPEG on a dark round.
        @MainActor func withPicture() -> Self {
            var one = self
            for side in [104.0, 72, 52] {                                    // the largest that keeps the whole activity under 4 KB
                one.picture = IslandPicture.make(face, side: side)
                if let all = try? JSONEncoder().encode(one), all.count < 3800 { return one }
            }
            one.picture = nil
            return one
        }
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
    var picture: Data? = nil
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
                IslandFace(name: face, picture: picture).frame(width: 48, height: 48)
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

/// The face on the island all day: the next lesson, the exam that is coming, and the mood.
enum IslandDay {
    static func state(_ life: Life, now: Date = .now) -> IslandAttributes.ContentState {
        let h = life.headline(now)
        let next = life.turns(after: now.addingTimeInterval(60)).first
        let face = life.look.isEmpty || life.asleep(now) ? life.pose(now).file : "face-picked"
        let soon = next.flatMap { $0.timeIntervalSince(now) < 3600 ? $0 : nil }
        return IslandAttributes.ContentState(title: h.big, detail: h.bottom, until: soon, face: face, top: h.top, exam: h.exam,
                                             short: h.bottom.components(separatedBy: " ").last ?? "")
    }

    /// Starts the day on the island, or brings the one there up to date.
    @MainActor static func keep(_ life: Life) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled, !life.week.isEmpty else { return }
        let now = state(life).withPicture()
        if let one = Activity<IslandAttributes>.activities.first(where: { $0.attributes.kind == .day && $0.activityState == .active }) {
            Task { await one.update(ActivityContent(state: now, staleDate: life.turns(after: .now.addingTimeInterval(60)).first)) }
        } else {
            _ = try? Activity.request(attributes: IslandAttributes(kind: .day, colour: now.exam ? 0x4FB0FF : 0x0A84FF),
                                      content: ActivityContent(state: now, staleDate: life.turns(after: .now.addingTimeInterval(60)).first), pushType: nil)
        }
    }
}

/// Today's mood, changed from the island: calm, happy, tired, angry, then round again.
struct NextMoodIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "غير مزاجي"
    init() {}
    func perform() async throws -> some IntentResult {
        var life = Life.read() ?? Life()
        let key = Day.key(.now), now = life.moods[key]
        life.moods[key] = Mood(rawValue: ((now?.rawValue ?? -1) + 1) % Mood.allCases.count)
        life.write()
        await IslandDay.keep(life)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

/// Makes the tiny face that travels inside the activity.
@MainActor enum IslandPicture {
    private static var made: [String: (source: Int, data: Data)] = [:]

    static func make(_ name: String, side: CGFloat = 104) -> Data? {
        guard let raw = Shared.load(name) ?? Shared.load(Pose.calm.file) else { return nil }
        let key = "\(name)@\(Int(side))"
        if let old = made[key], old.source == raw.hashValue { return old.data }
        guard let full = UIImage(data: raw) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = true
        let small = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { c in
            UIColor(red: 0.12, green: 0.15, blue: 0.24, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: side, height: side))
            full.draw(in: CGRect(x: 0, y: side * 0.04, width: side, height: side))
        }
        // HEIC keeps about twice the detail of a JPEG in the same few bytes
        var quality = 0.8, data = heic(small, quality) ?? small.jpegData(compressionQuality: quality)
        while let d = data, d.count > 2300, quality > 0.2 { quality -= 0.1; data = heic(small, quality) ?? small.jpegData(compressionQuality: quality) }
        if let data { made[key] = (raw.hashValue, data) }
        return data
    }

    private static func heic(_ image: UIImage, _ quality: Double) -> Data? {
        guard let cg = image.cgImage else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, "public.heic" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, cg, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? out as Data : nil
    }
}

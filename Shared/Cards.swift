import SwiftUI
import WidgetKit

/// The widget faces, drawn by the same code on the Home Screen and in the app's own gallery.
struct Snapshot: TimelineEntry {
    var date: Date
    var life: Life
    var ready = true
    static func now(_ date: Date = .now) -> Snapshot {
        let life = Life.read()
        return Snapshot(date: date, life: life ?? Life(), ready: life != nil || Shared.load(Pose.calm.file) != nil)
    }
}

/// One picture for each name. A widget draws many hours ahead within very little memory, so they all share it.
@MainActor enum Kept {
    private static var all: [String: (data: Data, image: UIImage)] = [:]
    static func image(_ name: String) -> UIImage? {
        guard let data = Shared.load(name) else { return nil }
        if let old = all[name], old.data == data { return old.image }
        guard let image = UIImage(data: data).map(small) else { return nil }
        all[name] = (data, image)
        return image
    }

    /// A small copy for the island and the lock screen card, which show nothing when a picture is big.
    static func thumb(_ name: String, side: CGFloat = 150) -> UIImage? {
        guard let data = Shared.load(name) else { return nil }
        let key = "\(name)@\(Int(side))"
        if let old = all[key], old.data == data { return old.image }
        guard let full = UIImage(data: data) else { return nil }
        let k = side / max(full.size.width * full.scale, full.size.height * full.scale), format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let to = CGSize(width: (full.size.width * full.scale * k).rounded(), height: (full.size.height * full.scale * k).rounded())
        let image = UIGraphicsImageRenderer(size: to, format: format).image { _ in full.draw(in: CGRect(origin: .zero, size: to)) }
        all[key] = (data, image)
        return image
    }

    /// The Home Screen refuses a widget, in every size, when one picture has more than about a million dots.
    private static func small(_ image: UIImage) -> UIImage {
        let w = image.size.width * image.scale, h = image.size.height * image.scale, k = sqrt(500_000 / (w * h))
        guard k < 1 else { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let to = CGSize(width: (w * k).rounded(.down), height: (h * k).rounded(.down))
        return UIGraphicsImageRenderer(size: to, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: to)) }
    }
}

/// The face, small enough for the island and the lock screen.
struct IslandFace: View {
    var name: String
    var picture: Data? = nil
    var body: some View {
        if let picture, let image = UIImage(data: picture) {
            Image(uiImage: image).resizable().scaledToFit().clipShape(.circle)
        } else if let image = Kept.thumb(name) ?? Kept.thumb(Pose.calm.file) {
            Image(uiImage: image).resizable().scaledToFit()
        } else {
            Image(systemName: "face.smiling").resizable().scaledToFit().fontWeight(.light).opacity(0.6)
        }
    }
}

struct FaceImage: View {
    var name: String
    var body: some View {
        if let image = Kept.image(name) ?? Kept.image(Pose.calm.file) {
            Image(uiImage: image).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit()
        } else {
            Image(systemName: "face.smiling").resizable().scaledToFit().fontWeight(.light).opacity(0.6).padding(12)
        }
    }
}

extension Snapshot {
    var face: String { life.look.isEmpty || life.asleep(date) ? life.pose(date).file : "face-picked" }
}

/// Said by a widget that could not reach the app's things.
struct NotYet: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "face.dashed").font(.largeTitle)
            Text("افتح Alike مرة").font(.headline)
            Text(Shared.route).font(.caption2.monospaced()).opacity(0.5)
        }
        .multilineTextAlignment(.center)
    }
}

struct FaceCard: View {
    var entry: Snapshot
    var body: some View {
        if entry.ready { FaceImage(name: entry.face).frame(maxWidth: .infinity, maxHeight: .infinity) } else { NotYet() }
    }
}

struct NextCard: View {
    var entry: Snapshot
    var wide = true
    var body: some View {
        let h = entry.life.headline(entry.date)
        ZStack(alignment: .bottomTrailing) {
            VStack(alignment: .leading, spacing: 2) {
                Text(h.top).font(.subheadline.weight(.semibold)).opacity(0.85)
                Text(h.big).font(.system(size: wide ? 25 : 21, weight: .bold)).lineLimit(2).minimumScaleFactor(0.7)
                Text(h.bottom).font(.subheadline)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.trailing, wide ? 118 : 0)
            FaceImage(name: h.exam ? Pose.focus.file : entry.face)
                .frame(width: wide ? 132 : 62, height: wide ? 132 : 62)
                .offset(x: wide ? 6 : 8, y: wide ? 14 : 10)
        }
        .foregroundStyle(.white)
    }
}

struct DayCard: View {
    var entry: Snapshot
    var body: some View {
        if let (day, all) = entry.life.nextDay(entry.date) {
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Day.title(day, from: entry.date)).font(.title2.bold())
                        Text("\(all.count) حصص، وتطلع \(Day.clock(all.last!.end))").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    FaceImage(name: entry.face).frame(width: 60, height: 60)
                }
                .padding(.bottom, 6)
                ForEach(all, id: \.index) { l in
                    let past = l.end <= entry.date, here = l.start <= entry.date && !past
                    HStack(spacing: 10) {
                        Image(systemName: symbol(for: l.subject)).frame(width: 24).foregroundStyle(Color.accentColor)
                        Text(l.title).fontWeight(here || l.exam != nil ? .bold : .medium).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 4)
                        Text(here ? "الحين" : Day.clock(l.start)).monospacedDigit().foregroundStyle(here ? Color.accentColor : .secondary)
                    }
                    .font(.subheadline)
                    .foregroundStyle(l.exam != nil ? Color.accentColor : .primary)
                    .opacity(past ? 0.4 : 1)
                    .frame(maxHeight: .infinity)
                }
            }
        } else {
            VStack(spacing: 8) { FaceImage(name: entry.face).frame(height: 120); Text("حط جدولك من صفحة يومي").font(.headline) }
        }
    }
}

struct SleepCard: View {
    var entry: Snapshot
    var body: some View {
        let next = entry.life.nextDay(entry.date), first = next?.lessons.first
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top) {
                Image(systemName: "moon.stars.fill").font(.title2).foregroundStyle(Color.accentColor)
                Spacer()
                FaceImage(name: Pose.sleepy.file).frame(width: 54, height: 54)
            }
            Spacer(minLength: 0)
            Text("نم \(Day.clock(entry.life.bed))").font(.title2.bold()).minimumScaleFactor(0.7)
            Text(first.map { "أول حصة \(Day.clock($0.start))" } ?? "ما عندك دوام").font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

struct MoodCard: View {
    var entry: Snapshot
    var body: some View {
        let today = entry.life.moods[Day.key(entry.date)]
        VStack(alignment: .leading, spacing: 10) {
            Text(today.map { "مزاجك اليوم \($0.name)" } ?? "كيف مزاجك اليوم؟").font(.headline)
            HStack(spacing: 8) {
                ForEach(Mood.allCases) { mood in
                    Button(intent: LogMood(mood)) {
                        VStack(spacing: 5) {
                            FaceImage(name: mood.pose.file)
                                .frame(width: 46, height: 46).padding(7)
                                .background(mood.colour.opacity(today == mood ? 0.9 : 0.28), in: .circle)
                            Text(mood.name).font(.caption.weight(today == mood ? .bold : .medium))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxHeight: .infinity)
    }
}

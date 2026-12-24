import SwiftUI
import CoreMotion

/// Pictures put together from the owner's face: a photo strip, a comic, a card for an occasion, and a player card.
/// Each is drawn as a SwiftUI view, so the same view is shown on the page and saved for sharing.

/// Faces for a list of stickers, drawn once and kept while the page is open.
@MainActor @Observable final class FaceSet {
    var pictures: [String: UIImage] = [:]

    func load(_ wanted: [Sticker], side: Double = 600) async {
        let known = Engine.shared.reactions
        for one in wanted where pictures[one.word] == nil {
            if Task.isCancelled { return }
            if let name = one.name(in: known) ?? known.randomElement(), let face = await Faces.shared.big(name, side: side) {
                withAnimation(.snappy) { pictures[one.word] = face }
            }
        }
    }
    subscript(_ one: Sticker) -> Image? { pictures[one.word].map { Image(uiImage: $0) } }
}

/// Saves a view as a picture file, ready for the share sheet.
@MainActor func pictureFile<V: View>(_ view: V, name: String, width: CGFloat) -> URL? {
    let renderer = ImageRenderer(content: view.frame(width: width).environment(\.layoutDirection, .rightToLeft))
    renderer.scale = 3
    guard let data = renderer.uiImage?.pngData() else { return nil }
    let url = URL.temporaryDirectory.appending(path: "Alike \(name).png")
    return (try? data.write(to: url, options: .atomic)) == nil ? nil : url
}

/// A page with one picture, its choices under it, and a share button.
private struct MakePage<Art: View, Choices: View>: View {
    @Environment(\.dismiss) private var dismiss
    var title: String
    var width: CGFloat
    @ViewBuilder var art: () -> Art
    @ViewBuilder var choices: () -> Choices
    @State private var file: URL?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    art().frame(width: width)
                    choices()
                    Button { file = pictureFile(art(), name: title, width: width) } label: {
                        Label("جهزها للإرسال", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent).controlSize(.extraLarge).font(.headline)
                    if let file { ShareLink(item: file) { Label("أرسلها", systemImage: "paperplane.fill").frame(maxWidth: .infinity) }.buttonStyle(.glass).controlSize(.extraLarge).font(.headline) }
                }
                .padding(.horizontal, 20).padding(.vertical, 10)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق", systemImage: "xmark") { dismiss() } } }
        }
    }
}

// MARK: Photo booth

struct BoothView: View {
    @State private var faces = FaceSet()
    @State private var picks: [Sticker] = [.joking, .laugh, .kiss, .secret]
    @State private var frame = 0
    @State private var words = "ليلة " + Date.now.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "ar")))
    private let frames: [(paper: Color, ink: Color)] = [(Color(hex: 0xF2EFE6), Color(hex: 0x5C0F1A)), (Color(hex: 0x5C0F1A), Color(hex: 0xF3D9A0)), (Color(hex: 0x0A84FF), .white), (Color(hex: 0x111111), .white)]

    var body: some View {
        MakePage(title: "كشك الصور", width: 210) {
            VStack(spacing: 10) {
                ForEach(picks) { one in
                    ZStack {
                        LinearGradient(colors: [Color(hex: 0xBFE0FF), Color(hex: 0x6FA8E8)], startPoint: .top, endPoint: .bottom)
                        if let face = faces[one] { face.resizable().scaledToFit().padding(4) } else { ProgressView() }
                    }
                    .frame(height: 140).clipped()
                }
                Text(words).font(.system(size: 14, weight: .bold)).foregroundStyle(frames[frame].ink).padding(.vertical, 6)
            }
            .padding([.horizontal, .top], 14).padding(.bottom, 4)
            .background(frames[frame].paper)
            .clipShape(.rect(cornerRadius: 6))
            .rotationEffect(.degrees(-2))
            .shadow(color: .black.opacity(0.4), radius: 18, y: 12)
        } choices: {
            HStack(spacing: 14) {
                ForEach(frames.indices, id: \.self) { i in
                    Circle().fill(frames[i].paper).frame(width: 34, height: 34)
                        .overlay(Circle().strokeBorder(.white.opacity(0.3)))
                        .padding(4).overlay(Circle().strokeBorder(.primary, lineWidth: frame == i ? 2.5 : 0))
                        .onTapGesture { withAnimation(.snappy) { frame = i } }
                }
            }
            TextField("الكلام تحت الصور", text: $words).textFieldStyle(.roundedBorder)
            Button("صور من جديد", systemImage: "camera.fill") { shuffle() }.buttonStyle(.glass).controlSize(.large)
        }
        .task(id: picks.map(\.word)) { await faces.load(picks) }
    }

    private func shuffle() {
        let all: [Sticker] = Sticker.Group.allCases.flatMap(\.all)
        var seen = Set<String>(), fresh: [Sticker] = []
        for one in all.shuffled() where seen.insert(one.word).inserted && fresh.count < 4 { fresh.append(one) }
        withAnimation(.snappy) { picks = fresh }
    }
}

// MARK: Comic

struct ComicView: View {
    @State private var faces = FaceSet()
    @State private var title = "ليلة الحلقة الأولى"
    @State private var lines = ["لا تحرق علي الحلقة!", "ههههه ما بقول", "سر بيننا", "بس الطقم يجنن"]
    @State private var writing = false
    private let cast: [Sticker] = [.peek, .laugh, .secret, .kiss]
    private let dots: [Color] = [Color(hex: 0xFFE98A), Color(hex: 0xC9EFFF), Color(hex: 0xFFD1DF), Color(hex: 0xD8F5C8)]

    var body: some View {
        MakePage(title: "كوميك", width: 340) {
            VStack(spacing: 8) {
                Text(title).font(.system(size: 20, weight: .black)).foregroundStyle(.black).padding(.top, 4)
                panel(0, height: 150)
                panel(1, height: 150)
                HStack(spacing: 8) { panel(2, height: 170); panel(3, height: 170) }
            }
            .padding(10)
            .background(Color(hex: 0xFFFDF5), in: .rect(cornerRadius: 10))
        } choices: {
            Picker("القصة", selection: $writing) { Text("تلقائي من يومك").tag(false); Text("اكتب القصة").tag(true) }.pickerStyle(.segmented)
            if writing {
                TextField("العنوان", text: $title).textFieldStyle(.roundedBorder)
                ForEach(lines.indices, id: \.self) { i in TextField("الفقاعة \(i + 1)", text: $lines[i]).textFieldStyle(.roundedBorder) }
            }
        }
        .task { await faces.load(cast, side: 500) }
    }

    private func panel(_ i: Int, height: CGFloat) -> some View {
        ZStack(alignment: .topTrailing) {
            Canvas { c, size in                                   // printed dots, like an old comic
                for x in stride(from: 0.0, to: size.width, by: 9) { for y in stride(from: 0.0, to: size.height, by: 9) {
                    c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 3.2, height: 3.2)), with: .color(.black.opacity(0.08)))
                } }
            }
            .background(dots[i])
            if let face = faces[cast[i]] { face.resizable().scaledToFit().frame(height: height * 0.95).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).offset(y: 12) }
            Text(lines[i]).font(.system(size: 15, weight: .heavy)).foregroundStyle(.black)
                .padding(.horizontal, 11).padding(.vertical, 8)
                .background(.white, in: .rect(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.black, lineWidth: 2.5))
                .padding(10)
        }
        .frame(height: height)
        .clipShape(.rect(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.black, lineWidth: 3))
    }
}

// MARK: Cards for occasions

struct OccasionView: View {
    @Environment(Store.self) private var store
    @State private var faces = FaceSet()
    @State private var kind = 0
    @State private var to = ""
    private let kinds: [(name: String, words: String, face: Sticker, colours: [Color])] = [
        ("عيد ميلاد", "كل عام وانت بخير 🎂", .kiss, [Color(hex: 0xFF9F0A), Color(hex: 0xFF375F), Color(hex: 0x8E1C5A)]),
        ("نجاح", "مبروك النجاح يا بطل 🎓", .laugh, [Color(hex: 0x30D158), Color(hex: 0x0A7A3A)]),
        ("عيد", "عيدك مبارك 🌙", .joking, [Color(hex: 0x5E5CE6), Color(hex: 0x1C1A5C)]),
        ("شكرًا", "شكرًا من القلب 💛", .call, [Color(hex: 0xFFD60A), Color(hex: 0xFF9F0A)]),
    ]

    var body: some View {
        let one = kinds[kind]
        MakePage(title: "بطاقات المناسبات", width: 330) {
            VStack(spacing: 8) {
                if let face = faces[one.face] { face.resizable().scaledToFit().frame(height: 200).shadow(color: .black.opacity(0.3), radius: 12, y: 10) }
                else { ProgressView().frame(height: 200) }
                if !to.isEmpty { Text("إلى \(to)").font(.subheadline.weight(.semibold)).opacity(0.85) }
                Text(one.words).font(.system(size: 26, weight: .heavy)).multilineTextAlignment(.center)
                Text("من \(store.life.name.isEmpty ? "صاحبك" : store.life.name)").font(.subheadline.weight(.semibold)).opacity(0.85)
            }
            .foregroundStyle(.white)
            .padding(.vertical, 26).padding(.horizontal, 18)
            .frame(maxWidth: .infinity)
            .background(LinearGradient(colors: one.colours, startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 30))
        } choices: {
            Picker("المناسبة", selection: $kind.animation(.snappy)) { ForEach(kinds.indices, id: \.self) { Text(kinds[$0].name).tag($0) } }.pickerStyle(.segmented)
            TextField("اسم صاحبك", text: $to).textFieldStyle(.roundedBorder)
        }
        .task { await faces.load(kinds.map(\.face)) }
    }
}

// MARK: Player card

/// The phone's tilt, for the shine on the card. Reading the motion needs no permission.
@MainActor @Observable final class Tilt {
    var x = 0.0
    var y = 0.0
    private let motion = CMMotionManager()
    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1 / 60
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let a = data?.attitude else { return }
            x = max(-1, min(1, a.roll / 0.6)); y = max(-1, min(1, (a.pitch - 0.7) / 0.6))
        }
    }
    func stop() { motion.stopDeviceMotionUpdates() }
}

struct PlayerCardView: View {
    @Environment(Store.self) private var store
    @Environment(Model.self) private var model
    @State private var faces = FaceSet()
    @State private var tilt = Tilt()

    var body: some View {
        MakePage(title: "بطاقة اللاعب", width: 290) {
            card
        } choices: {
            Label("ميّل الجوال وتشوف اللمعة تتحرك", systemImage: "rotate.3d").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
        }
        .task { await faces.load([.whatever]) }
        .onAppear { tilt.start() }
        .onDisappear { tilt.stop() }
    }

    /// The numbers come from the owner's own days, so they change as the days do.
    private var stats: [(String, Int)] {
        let moods = store.life.moods.values, good = moods.filter { $0 == .calm || $0 == .happy }.count
        let mood = moods.isEmpty ? 75 : 50 + good * 49 / max(moods.count, 1)
        let style = min(99, 60 + model.faces.count * 6)
        let friends = min(99, 55 + store.friends.count * 9)
        let study = min(99, 60 + store.life.exams.count * 8)
        let seed = Day.calendar.ordinality(of: .day, in: .year, for: .now) ?? 1
        return [("مزاج", mood), ("ستايل", style), ("ضحك", 80 + seed % 20), ("مذاكرة", study), ("شلة", friends), ("نوم", 55 + (seed * 7) % 40)]
    }

    private var card: some View {
        let all = stats, total = all.map(\.1).reduce(0, +) / all.count
        let gold = [Color(hex: 0xF6E3A1), Color(hex: 0xC9A24A), Color(hex: 0x8A6A1F), Color(hex: 0xF1D98A)], ink = Color(hex: 0x2A1E05)
        return ZStack(alignment: .top) {
            LinearGradient(colors: gold, startPoint: .topLeading, endPoint: .bottomTrailing)
            LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: .white.opacity(0.55), location: 0.45), .init(color: Color(hex: 0x8FE3FF).opacity(0.35), location: 0.5), .init(color: Color(hex: 0xFF9AD5).opacity(0.35), location: 0.55), .init(color: .clear, location: 0.7)],
                           startPoint: UnitPoint(x: 0.5 + tilt.x * 0.6 - 0.5, y: 0), endPoint: UnitPoint(x: 0.5 + tilt.x * 0.6 + 0.5, y: 1))
                .blendMode(.overlay)
            VStack(spacing: 0) {
                HStack(alignment: .top) {
                    if let face = faces[.whatever] { face.resizable().scaledToFit().frame(height: 220) } else { ProgressView().frame(height: 220) }
                    Spacer(minLength: 0)
                    VStack(spacing: 2) {
                        Text("\(total)").font(.system(size: 46, weight: .heavy, design: .rounded))
                        Text("ستايل").font(.subheadline.weight(.bold))
                        Image(systemName: "crown.fill").font(.title3)
                    }
                    .padding(.top, 8)
                }
                Divider().overlay(ink.opacity(0.35))
                Text(store.life.name.isEmpty ? "أنا" : store.life.name).font(.system(size: 26, weight: .heavy)).padding(.vertical, 8)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 6) {
                    ForEach(all, id: \.0) { name, value in
                        HStack(spacing: 4) { Text("\(value)").font(.system(size: 20, weight: .heavy, design: .rounded)); Text(name).font(.footnote.weight(.bold)) }
                    }
                }
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 26)
        }
        .frame(height: 420)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 26, bottomLeadingRadius: 60, bottomTrailingRadius: 60, topTrailingRadius: 26))
        .shadow(color: Color(hex: 0xC9A24A).opacity(0.35), radius: 24, y: 14)
        .rotation3DEffect(.degrees(tilt.x * 12), axis: (x: 0, y: 1, z: 0))
        .rotation3DEffect(.degrees(-tilt.y * 10), axis: (x: 1, y: 0, z: 0))
    }
}

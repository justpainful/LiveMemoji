import PhotosUI
import SwiftUI
import WidgetKit

/// Makes one widget: size, colour or photo, what the Memoji does and what it says. The preview is the widget itself.
struct MakerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Model.self) private var model
    @Environment(Store.self) private var store
    @State var custom: Custom
    @State private var photo: UIImage?
    @State private var face: UIImage?
    @State private var chosen: PhotosPickerItem?
    @State private var saved = false
    @FocusState private var typing: Bool

    private static let colours = [0x0A7AFF, 0x5E5CE6, 0xFF375F, 0xFF9F0A, 0xFFD60A, 0x30D158, 0x64D2FF, 0x1C1C1E, 0xF2F2F7]
    private static let inks = [0xFFFFFF, 0x1C1C1E, 0xFFD60A, 0x0A7AFF, 0xFF375F]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                preview
                ScrollView {
                    VStack(spacing: 14) { back; who; words }.padding(.horizontal, 16).padding(.vertical, 6).padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(store.customs.contains { $0.id == custom.id } ? "عدل ودجتك" : "ودجت جديد")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("احفظ", systemImage: "checkmark") { save() } }
            }
            .alert("انحفظ ودجتك", isPresented: $saved) { Button("تم") { dismiss() } } message: {
                Text("اضغط مطول على الشاشة الرئيسية، تعديل، إضافة ودجت، وابحث عن Alike. اختر «ودجتي» بالمقاس \(custom.size.name).\nعندك أكثر من واحد؟ اضغط مطول على الودجت واختر أيهم.")
            }
        }
        .interactiveDismissDisabled()
        .task {
            if custom.photo { photo = UIImage(contentsOfFile: Self.whole(custom).path) ?? Shared.load(custom.photoFile).flatMap(UIImage.init(data:)) }
            await drawFace()
        }
        .onChange(of: chosen) { Task { await take() } }
    }

    // MARK: Preview

    private var preview: some View {
        let size = custom.size.points, scale = custom.size == .large ? 0.68 : custom.size == .medium ? 0.94 : 1.12
        return VStack(spacing: 12) {
            CustomFront(custom: custom, face: face, words: custom.wordsFromDay ? store.life.words(.now) : custom.words) { part, at in
                if part == .face { (custom.faceX, custom.faceY) = (at.x, at.y) } else { (custom.wordsX, custom.wordsY) = (at.x, at.y) }
            }
            .background { CustomBack(custom: custom, photo: photo) }
            .frame(width: size.width, height: size.height)
            .clipShape(.rect(cornerRadius: 28, style: .continuous))
            .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
            .scaleEffect(scale)
            .frame(width: size.width * scale, height: size.height * scale)
            Text("اسحب وجهك والكلام وين ما تبي").font(.footnote).foregroundStyle(.secondary)
            Picker("المقاس", selection: Binding(get: { custom.size }, set: { custom.size = $0; custom.arrange() })) {
                ForEach(Custom.Size.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: custom.size)
    }

    // MARK: Choices

    private var back: some View {
        card("الخلفية", "paintpalette.fill") {
            swatches(Self.colours, picked: custom.photo ? nil : custom.colour, set: { custom.colour = $0; custom.photo = false }, other: custom.colour)
            HStack(spacing: 10) {
                PhotosPicker(selection: $chosen, matching: .images) {
                    Label(custom.photo ? "غير الصورة" : "صورة من الألبوم", systemImage: "photo.fill").frame(maxWidth: .infinity)
                }
                if custom.photo { Button("شيل الصورة", systemImage: "trash") { custom.photo = false; chosen = nil }.labelStyle(.iconOnly) }
            }
            .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large).font(.headline)
            if custom.photo { slider("تغميق", "circle.lefthalf.filled", $custom.shade, 0...0.7) }
        }
    }

    private var who: some View {
        card("شخصيتي", "face.smiling") {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    tile(picked: custom.who == .day) { custom.who = .day; Task { await drawFace() } } label: {
                        VStack(spacing: 2) { FaceImage(name: Pose.happy.file).frame(height: 48); Text("مع يومي").font(.caption.weight(.semibold)) }
                    }
                    tile(picked: custom.who == .none) { custom.who = .none } label: {
                        VStack(spacing: 6) { Image(systemName: "nosign").font(.title2); Text("بدونه").font(.caption.weight(.semibold)) }
                    }
                    ForEach(model.reactions, id: \.self) { name in
                        tile(picked: custom.who == .move && custom.move == name) { custom.who = .move; custom.move = name; Task { await drawFace() } } label: { MoveThumb(name: name) }
                            .accessibilityLabel(Engine.shared.title(forReaction: name))
                    }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 84)
            .padding(.horizontal, -16)
            if custom.who != .none { slider("الحجم", "arrow.up.left.and.arrow.down.right", $custom.faceSize, 0.3...1.3) }
        }
    }

    private var words: some View {
        card("وش يقول", "text.bubble.fill") {
            if !custom.wordsFromDay {
                TextField("اكتب أي شي", text: $custom.words, axis: .vertical)
                    .focused($typing).lineLimit(1...3).font(.body)
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 14))
            }
            Toggle(isOn: $custom.wordsFromDay) { Label("كلام يتغير مع يومي", systemImage: "calendar") }
            Toggle(isOn: $custom.bubble) { Label("داخل فقاعة", systemImage: "bubble.fill") }
            Toggle(isOn: $custom.round) { Label("خط مدور", systemImage: "textformat") }
            swatches(Self.inks, picked: custom.ink, set: { custom.ink = $0 }, other: custom.ink)
            slider("حجم الكلام", "textformat.size", $custom.wordsSize, 12...44)
        }
    }

    // MARK: Pieces

    private func card(_ title: String, _ symbol: String, @ViewBuilder _ inside: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: symbol).font(.headline)
            inside()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26))
        .clipShape(.rect(cornerRadius: 26))
    }

    private func swatches(_ all: [Int], picked: Int?, set: @escaping (Int) -> Void, other: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(all, id: \.self) { hex in
                Button { set(hex) } label: {
                    Circle().fill(Color(hex: hex)).stroke(Color(.separator), lineWidth: 0.5).frame(width: 27, height: 27)
                        .padding(3.5).overlay { if picked == hex { Circle().strokeBorder(Color.accentColor, lineWidth: 2.5) } }
                }
                .buttonStyle(.plain).frame(maxWidth: .infinity)
            }
            ColorPicker("لون ثاني", selection: Binding(get: { Color(hex: other) }, set: { set($0.hex) }), supportsOpacity: false).labelsHidden().frame(maxWidth: .infinity)
        }
    }

    private func slider(_ title: String, _ symbol: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack(spacing: 12) {
            Label(title, systemImage: symbol).frame(width: 128, alignment: .leading)
            Slider(value: value, in: range).accessibilityLabel(title)
        }
    }

    private func tile(picked: Bool, _ act: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        Button(action: act) {
            label().frame(width: 80, height: 80).background(Color.sky, in: .rect(cornerRadius: 20))
                .overlay { if picked { RoundedRectangle(cornerRadius: 20).strokeBorder(Color.accentColor, lineWidth: 3) } }
        }
        .buttonStyle(.plain)
    }

    // MARK: Work

    /// The whole photo stays in the app, for changing the size later.
    static func whole(_ custom: Custom) -> URL { URL.documentsDirectory.appending(path: custom.photoFile + ".jpg") }

    private func drawFace() async {
        if custom.who == .move, !custom.move.isEmpty {
            let name = custom.move
            let image = await Faces.shared.move(name) ?? Shared.load(custom.faceFile).flatMap(UIImage.init(data:))
            if custom.who == .move, custom.move == name { face = image }
        } else {
            face = (Shared.load(Snapshot(date: .now, life: store.life).face) ?? Shared.load(Pose.calm.file)).flatMap(UIImage.init(data:))
        }
    }

    private func take() async {
        guard let raw = try? await chosen?.loadTransferable(type: Data.self), let image = UIImage(data: raw)?.fitted(1800) else { return }
        photo = image
        custom.photo = true
    }

    private func save() {
        typing = false
        if custom.photo, let photo, let raw = photo.filling(custom.size.points, dots: 480_000).jpegData(compressionQuality: 0.82) {
            Shared.save(raw, as: custom.photoFile)
            try? photo.jpegData(compressionQuality: 0.9)?.write(to: Self.whole(custom), options: .atomic)
        } else {
            custom.photo = false
            Shared.drop(custom.photoFile)
            try? FileManager.default.removeItem(at: Self.whole(custom))
        }
        if custom.who == .move, let raw = face?.pngData() { Shared.save(raw, as: custom.faceFile) } else { Shared.drop(custom.faceFile) }
        if let i = store.customs.firstIndex(where: { $0.id == custom.id }) { store.customs[i] = custom } else { store.customs.append(custom) }
        store.keepCustoms()
        saved = true
    }
}

private struct MoveThumb: View {
    var name: String
    @State private var image: UIImage?
    var body: some View {
        Group { if let image { Image(uiImage: image).resizable().scaledToFit().padding(7) } else { ProgressView() } }
            .task { image = await Faces.shared.move(name) }
    }
}

/// The owner's widgets in the gallery: tap to change, hold to remove, plus to make one.
struct MineRow: View {
    @Environment(Store.self) private var store
    @State private var open: Custom?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("ودجتي", systemImage: "square.grid.2x2").font(.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    Button { open = Custom() } label: {
                        VStack(spacing: 8) { Image(systemName: "plus").font(.title.weight(.semibold)); Text("ودجت جديد").font(.subheadline.weight(.semibold)) }
                            .foregroundStyle(.white).frame(width: 130, height: 130).background(Color.accentColor, in: .rect(cornerRadius: 24))
                    }
                    ForEach(store.customs.reversed()) { one in
                        Button { open = one } label: { small(one) }
                            .contextMenu {
                                Button("عدله", systemImage: "pencil") { open = one }
                                Button("احذفه", systemImage: "trash", role: .destructive) { store.drop(one) }
                            }
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.horizontal, -20)
            .buttonStyle(.plain)
        }
        .sheet(item: $open) { MakerView(custom: $0) }
    }

    private func small(_ one: Custom) -> some View {
        let size = one.size.points, scale = 130 / size.height
        return CustomFront(custom: one, face: Kept.image(one.who == .move ? one.faceFile : Snapshot(date: .now, life: store.life).face), words: one.wordsFromDay ? store.life.words(.now) : one.words)
            .background { CustomBack(custom: one, photo: one.photo ? Kept.image(one.photoFile) : nil) }
            .frame(width: size.width, height: size.height)
            .clipShape(.rect(cornerRadius: 24 / scale))
            .scaleEffect(scale)
            .frame(width: size.width * scale, height: 130)
    }
}

extension Color {
    var hex: Int {
        var (r, g, b, a): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        let part = { (v: CGFloat) in Int((min(1, max(0, v)) * 255).rounded()) }
        return part(r) << 16 | part(g) << 8 | part(b)
    }
}

extension UIImage {
    /// The middle of the picture in this shape, with at most this many dots.
    func filling(_ shape: CGSize, dots: CGFloat) -> UIImage {
        let k = min(3, sqrt(dots / (shape.width * shape.height))), to = CGSize(width: (shape.width * k).rounded(.down), height: (shape.height * k).rounded(.down))
        let grow = max(to.width / size.width, to.height / size.height), w = size.width * grow, h = size.height * grow
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: to, format: format).image { _ in draw(in: CGRect(x: (to.width - w) / 2, y: (to.height - h) / 2, width: w, height: h)) }
    }

    /// Upright, and no longer than this on its long side.
    func fitted(_ most: CGFloat) -> UIImage {
        let k = min(1, most / max(size.width * scale, size.height * scale)), to = CGSize(width: size.width * scale * k, height: size.height * scale * k)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: to, format: format).image { _ in draw(in: CGRect(origin: .zero, size: to)) }
    }
}

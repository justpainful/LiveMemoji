import Photos
import PhotosUI
import SwiftUI

/// How a profile picture looks: the backdrop, the light and where the face sits.
struct AvatarLook: Equatable {
    /// Two colours from top to bottom, the way iOS colours a contact's poster.
    struct Back: Equatable, Identifiable { var name: String, top: Int, bottom: Int; var id: String { name } }
    enum Light: Int, CaseIterable, Identifiable {
        case plain, soft, studio, rim, night
        var id: Int { rawValue }
        var name: String { ["بدون", "ناعمة", "استديو", "حافة", "ليلية"][rawValue] }
        var symbol: String { ["circle.slash", "sun.min.fill", "light.max", "circle.lefthalf.filled", "moon.fill"][rawValue] }
    }

    static let backs = [
        Back(name: "أزرق", top: 0x64B5FF, bottom: 0x0A6CFF), Back(name: "سماوي", top: 0x9BE8FF, bottom: 0x18A7E0),
        Back(name: "نعناعي", top: 0xA6F2DD, bottom: 0x14B8A6), Back(name: "أخضر", top: 0x9BEFA5, bottom: 0x24B24B),
        Back(name: "أصفر", top: 0xFFE98A, bottom: 0xFFB800), Back(name: "برتقالي", top: 0xFFC98A, bottom: 0xFF7A1A),
        Back(name: "أحمر", top: 0xFF9C96, bottom: 0xF0383B), Back(name: "وردي", top: 0xFFB0CB, bottom: 0xFF3D77),
        Back(name: "بنفسجي", top: 0xD5B3FF, bottom: 0x8E4BE8), Back(name: "نيلي", top: 0xAFB3FF, bottom: 0x4F4CD9),
        Back(name: "رمادي", top: 0xC7CBD4, bottom: 0x7D8391), Back(name: "أسود", top: 0x3A3D46, bottom: 0x0B0C10),
        Back(name: "أبيض", top: 0xFFFFFF, bottom: 0xDCE1EA),
    ]

    var back = backs[0]
    var own: Int?                       // one colour of the owner's choice
    var photo = false
    var clear = false
    var blur = 0.0
    var light = Light.soft
    var angle = 0.5                     // where the light comes from: 0 left, 1 right
    var power = 0.6
    var size = 0.84
    var x = 0.5
    var y = 0.56
    var turn = 0.0
}

extension AvatarLook {
    var colours: (top: Color, bottom: Color) {
        if let own { return (Color(hex: own).mix(with: .white, by: 0.28), Color(hex: own)) }
        return (Color(hex: back.top), Color(hex: back.bottom))
    }
    /// Where the light comes from: -1 left, 1 right.
    var from: CGFloat { angle * 2 - 1 }
}

/// The wall behind the face: a colour or a photo, with the light on it. Any shape.
struct LitBack: View {
    var look: AvatarLook
    var photo: UIImage?
    var size: CGSize

    private var colours: (top: Color, bottom: Color) { look.colours }
    private var from: CGFloat { look.from }

    var body: some View {
        ZStack {
            if look.photo, let photo {
                Color.black.overlay { Image(uiImage: photo).resizable().scaledToFill().blur(radius: size.height * 0.06 * look.blur) }.clipped()
            } else {
                LinearGradient(colors: [colours.top, colours.bottom], startPoint: .top, endPoint: .bottom)
            }
            switch look.light {
            case .plain: EmptyView()
            case .soft: glow(.white, 0.42, 0.62)
            case .studio: glow(.white, 0.62, 0.46)
            case .rim: glow(.white, 0.25, 0.5); LinearGradient(colors: [.clear, .black.opacity(0.35 * look.power)], startPoint: .center, endPoint: .bottom)
            case .night: Color.black.opacity(0.55 * look.power); glow(colours.top, 0.75, 0.5)
            }
        }
    }

    /// The light on the wall behind the head.
    private func glow(_ colour: Color, _ strength: Double, _ reach: CGFloat) -> some View {
        // fades like real light: no bright dot in the middle and no edge where it ends
        RadialGradient(stops: (0...12).map { i in
            let t = Double(i) / 12, fall = 0.5 + 0.5 * cos(.pi * t)
            return .init(color: colour.opacity(strength * (0.4 + look.power * 0.6) * fall), location: t)
        }, center: UnitPoint(x: 0.5 + from * 0.22, y: 0.38), startRadius: 0, endRadius: max(size.height, size.width * 0.55) * reach * 1.35)
    }
}

/// The Memoji with the same light on it. `unit` is the size of the picture it stands in.
struct LitFace: View {
    var look: AvatarLook
    var image: UIImage
    var big: CGFloat
    var unit: CGFloat

    private var colours: (top: Color, bottom: Color) { look.colours }
    private var from: CGFloat { look.from }

    var body: some View {
        let face = Image(uiImage: image).resizable().interpolation(.high).scaledToFit().frame(width: big, height: big)
        return ZStack {
            if !look.clear, look.light != .plain {                                          // the soft shadow on the wall
                face.colorMultiply(.black).opacity(0.28).blur(radius: unit * 0.035).offset(x: -from * unit * 0.03, y: unit * 0.035)
            }
            face
            if look.light != .plain { shade.frame(width: big, height: big).mask { face } }
            if look.light == .rim || look.light == .night { edge(face, big) }
        }
    }

    /// Light on one side of the face and shadow on the other.
    private var shade: some View {
        let near = UnitPoint(x: 0.5 + from * 0.5, y: 0), far = UnitPoint(x: 0.5 - from * 0.5, y: 1)
        let (up, down): (Double, Double) = switch look.light {
        case .plain: (0, 0)
        case .soft: (0.22, 0.12)
        case .studio: (0.42, 0.34)
        case .rim: (0.10, 0.45)
        case .night: (0.05, 0.62)
        }
        return ZStack {
            LinearGradient(colors: [.white.opacity(up * look.power), .clear], startPoint: near, endPoint: .center).blendMode(.softLight)
            LinearGradient(colors: [.clear, .black.opacity(down * look.power)], startPoint: UnitPoint(x: 0.5 + from * 0.15, y: 0.3), endPoint: far).blendMode(.multiply)
        }
    }

    /// A bright line on the edge that faces the light.
    private func edge(_ face: some View, _ big: CGFloat) -> some View {
        (look.light == .night ? colours.top : Color.white)
            .frame(width: big, height: big)
            .mask { face }
            .overlay { face.colorMultiply(.black).offset(x: -(from == 0 ? 0.35 : from) * big * 0.022, y: big * 0.016).blur(radius: big * 0.008).blendMode(.destinationOut) }
            .compositingGroup()
            .opacity(0.35 + look.power * 0.6)
    }
}

/// The picture itself. Everything is a part of the side, so the preview and the saved file are the same drawing.
struct AvatarArt: View {
    var look: AvatarLook
    var face: UIImage?
    var photo: UIImage?
    var side: CGFloat

    var body: some View {
        ZStack {
            if !look.clear { LitBack(look: look, photo: photo, size: CGSize(width: side, height: side)) }
            if let face {
                LitFace(look: look, image: face, big: side * look.size, unit: side)
                    .rotationEffect(.degrees(look.turn))
                    .position(x: side * look.x, y: side * look.y)
            }
        }
        .frame(width: side, height: side)
        .clipped()
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Makes a profile picture of the Memoji and saves it at full quality.
struct AvatarView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var scale
    @Environment(Model.self) private var model
    @State private var look = AvatarLook()
    @State private var move = ""
    @State private var face: UIImage?
    @State private var photo: UIImage?
    @State private var round = false
    @State private var drawing = false
    @State private var said: String?
    @State private var file: URL?

    static let side: CGFloat = 2048

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                preview
                ScrollView {
                    VStack(spacing: 14) { pose; BackCard(look: $look, photo: $photo); LightCard(look: $look); place }.padding(.horizontal, 16).padding(.vertical, 6).padding(.bottom, 24)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("صورة افتار")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("احفظ في الصور", systemImage: "square.and.arrow.down") { Task { await save() } }.disabled(face == nil || drawing) }
            }
            .alert(said ?? "", isPresented: .init(get: { said != nil }, set: { if !$0 { said = nil } })) { Button("تم") {} }
        }
        .task {
            #if DEBUG
            tryLook()
            #endif
            if move.isEmpty { move = Pose.happy.moves.first(where: model.reactions.contains) ?? model.reactions.first ?? "" }
            await draw()
            #if DEBUG
            if CommandLine.arguments.contains("-try-look") { keepTry() }
            #endif
        }
        .onChange(of: move) { Task { await draw() } }
    }

    private var preview: some View {
        VStack(spacing: 10) {
            GeometryReader { box in
                AvatarArt(look: look, face: face, photo: photo, side: box.size.width)
                    .background { if look.clear { Squares() } }
                    .overlay { if drawing { ProgressView().controlSize(.large).tint(.white) } }
                    .clipShape(round ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 34, style: .continuous)))
                    .shadow(color: .black.opacity(0.2), radius: 18, y: 8)
                    .gesture(DragGesture(minimumDistance: 2).onChanged { drag in
                        let x = drag.location.x / box.size.width, y = drag.location.y / box.size.height
                        look.x = abs(x - 0.5) < 0.02 ? 0.5 : min(1, max(0, x)); look.y = min(1.1, max(0, y))
                    })
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 290)
            Text("اسحب وجهك وين ما تبي").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.top, 8).padding(.bottom, 10)
        .frame(maxWidth: .infinity)
    }

    private var pose: some View {
        ArtCard("الحركة", "face.smiling") {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(model.reactions, id: \.self) { name in
                        Button { move = name } label: {
                            MoveThumb(name: name).frame(width: 80, height: 80).background(Color.sky, in: .rect(cornerRadius: 20))
                                .overlay { if move == name { RoundedRectangle(cornerRadius: 20).strokeBorder(Color.accentColor, lineWidth: 3) } }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Engine.shared.title(forReaction: name))
                    }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 84).padding(.horizontal, -16)
        }
    }

    private var place: some View {
        ArtCard("الشكل", "crop") {
            Toggle(isOn: $round) { Label("شوفها دائرة", systemImage: "circle.dashed") }
            ArtSlider("الحجم", "arrow.up.left.and.arrow.down.right", $look.size, 0.4...1.4)
            ArtSlider("الميلان", "rotate.right", $look.turn, -30...30)
            if let file { ShareLink(item: file) { Label("أرسلها", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large).font(.headline) }
        }
    }

    #if DEBUG
    /// The simulator run looks at several of them, and at the full size file.
    private func tryLook() {
        guard let i = CommandLine.arguments.firstIndex(of: "-try-look"), let n = Int(CommandLine.arguments[i + 1]) else { return }
        look.light = AvatarLook.Light(rawValue: n % 5) ?? .plain
        look.back = AvatarLook.backs[[0, 0, 5, 11, 8, 11, 7][n]]
        look.angle = n % 2 == 0 ? 0.1 : 0.85
        look.power = 0.8
        if n == 6 { look.clear = true; look.turn = -10 }
    }
    private func keepTry() {
        let art = ImageRenderer(content: AvatarArt(look: look, face: face, photo: photo, side: Self.side / 2))
        art.scale = 2
        let n = CommandLine.arguments[CommandLine.arguments.firstIndex(of: "-try-look")! + 1]
        try? art.uiImage?.pngData()?.write(to: URL.documentsDirectory.appending(path: "try-\(n).png"))
    }
    #endif

    // MARK: Work

    /// The small picture first, then the big one in its place.
    private func draw() async {
        guard !move.isEmpty else { return }
        let name = move
        drawing = true
        defer { if move == name { drawing = false } }
        if let quick = await Faces.shared.move(name), move == name { face = quick }
        if let big = await Faces.shared.big(name), move == name { face = big }
    }

    private func save() async {
        let art = ImageRenderer(content: AvatarArt(look: look, face: face, photo: photo, side: Self.side / 2))
        art.scale = 2
        art.isOpaque = !look.clear
        guard let data = art.uiImage?.pngData() else { said = "ما قدرت أرسم الصورة"; return }
        let url = URL.temporaryDirectory.appending(path: "Alike.png")
        try? data.write(to: url, options: .atomic)
        file = url
        said = await Gallery.keep(data)
    }
}

/// The pattern that stands for nothing.
private struct Squares: View {
    var body: some View {
        Canvas { c, size in
            let n = 14, s = size.width / CGFloat(n)
            c.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(.systemGray5)))
            for i in 0..<n { for j in 0..<n where (i + j) % 2 == 0 { c.fill(Path(CGRect(x: CGFloat(i) * s, y: CGFloat(j) * s, width: s, height: s)), with: .color(Color(.systemGray6))) } }
        }
    }
}

// MARK: Shared with the banner page

struct ArtCard<Inside: View>: View {
    var title: String
    var symbol: String
    var inside: Inside
    init(_ title: String, _ symbol: String, @ViewBuilder _ inside: () -> Inside) { self.title = title; self.symbol = symbol; self.inside = inside() }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) { Label(title, systemImage: symbol).font(.headline); inside }
            .frame(maxWidth: .infinity, alignment: .leading).padding(16)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26)).clipShape(.rect(cornerRadius: 26))
    }
}

struct ArtSlider: View {
    var title: String
    var symbol: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    init(_ title: String, _ symbol: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) { self.title = title; self.symbol = symbol; _value = value; self.range = range }
    var body: some View {
        HStack(spacing: 12) { Label(title, systemImage: symbol).frame(width: 112, alignment: .leading); Slider(value: $value, in: range).accessibilityLabel(title) }
    }
}

struct BackCard: View {
    @Binding var look: AvatarLook
    @Binding var photo: UIImage?
    var clearable = true
    @State private var chosen: PhotosPickerItem?

    var body: some View {
        ArtCard("الخلفية", "paintpalette.fill") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(AvatarLook.backs) { one in
                        Button { look.back = one; look.own = nil; look.photo = false; look.clear = false } label: {
                            Circle().fill(LinearGradient(colors: [Color(hex: one.top), Color(hex: one.bottom)], startPoint: .top, endPoint: .bottom))
                                .stroke(Color(.separator), lineWidth: 0.5).frame(width: 42, height: 42).padding(4)
                                .overlay { if look.back == one, look.own == nil, !look.photo, !look.clear { Circle().strokeBorder(Color.accentColor, lineWidth: 3) } }
                        }
                        .buttonStyle(.plain).accessibilityLabel(one.name)
                    }
                    ColorPicker("لون ثاني", selection: Binding(get: { Color(hex: look.own ?? look.back.bottom) }, set: { look.own = $0.hex; look.photo = false; look.clear = false }), supportsOpacity: false)
                        .labelsHidden().scaleEffect(1.3).frame(width: 50, height: 50)
                }
                .padding(.horizontal, 16)
            }
            .padding(.horizontal, -16)
            PhotosPicker(selection: $chosen, matching: .images) {
                Label(look.photo ? "غير الصورة" : "صورة من الألبوم", systemImage: "photo.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large).font(.headline)
            if look.photo { ArtSlider("تمويه", "camera.aperture", $look.blur, 0...1) }
            if clearable { Toggle(isOn: $look.clear) { Label("بدون خلفية", systemImage: "square.dashed") } }
        }
        .onChange(of: chosen) { Task { await take() } }
    }

    private func take() async {
        guard let raw = try? await chosen?.loadTransferable(type: Data.self), let image = UIImage(data: raw)?.fitted(2400) else { return }
        photo = image; look.photo = true; look.clear = false; look.own = nil
    }
}

struct LightCard: View {
    @Binding var look: AvatarLook

    var body: some View {
        ArtCard("الإضاءة", "light.max") {
            HStack(spacing: 8) {
                ForEach(AvatarLook.Light.allCases) { one in
                    Button { look.light = one } label: {
                        VStack(spacing: 6) { Image(systemName: one.symbol).font(.title3); Text(one.name).font(.caption.weight(.semibold)) }
                            .frame(maxWidth: .infinity).frame(height: 62)
                            .foregroundStyle(look.light == one ? Color.white : Color.primary)
                            .background(look.light == one ? Color.accentColor : Color(.tertiarySystemFill), in: .rect(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
            }
            if look.light != .plain {
                ArtSlider("القوة", "sun.max.fill", $look.power, 0...1)
                ArtSlider("المكان", "arrow.left.and.right", $look.angle, 0...1).environment(\.layoutDirection, .leftToRight)
            }
        }
    }
}

/// Into the owner's photos, and what to tell them.
enum Gallery {
    static func keep(_ data: Data) async -> String {
        guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { return "ما عندي إذن للصور. تقدر ترسلها من زر أرسلها تحت" }
        do {
            try await PHPhotoLibrary.shared().performChanges { PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil) }
            return "انحفظت في الصور"
        } catch { return "ما انحفظت. جرب زر أرسلها تحت" }
    }
}

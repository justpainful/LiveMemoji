import SwiftUI

/// The sizes that the apps ask for. `live` is the middle part that every screen shows, `spot` is where the app puts the profile picture.
struct BannerShape: Identifiable, Equatable {
    var name: String
    var symbol: String
    var w: CGFloat
    var h: CGFloat
    var live = CGSize(width: 1, height: 1)
    var spot: (x: CGFloat, r: CGFloat)?
    var id: String { name }
    static func == (a: BannerShape, b: BannerShape) -> Bool { a.name == b.name }

    static let all = [
        BannerShape(name: "بانر ديسكورد", symbol: "gamecontroller.fill", w: 2040, h: 720, live: CGSize(width: 0.96, height: 0.94), spot: (0.18, 0.135)),
        BannerShape(name: "هيدر اكس", symbol: "at", w: 3000, h: 1200, live: CGSize(width: 0.96, height: 0.84), spot: (0.14, 0.10)),
        BannerShape(name: "بانر سيرفر", symbol: "person.3.fill", w: 1920, h: 1080),
        BannerShape(name: "يوتيوب", symbol: "play.rectangle.fill", w: 2560, h: 1440, live: CGSize(width: 0.604, height: 0.294)),
        BannerShape(name: "تويتش", symbol: "tv.fill", w: 2400, h: 960),
    ]
}

struct BannerLook: Equatable {
    enum Plan: Int, CaseIterable, Identifiable {
        case one, row, loose, pattern
        var id: Int { rawValue }
        var name: String { ["واحد", "صف", "موزع", "نقشة"][rawValue] }
        var symbol: String { ["person.crop.square", "person.3.fill", "sparkles", "square.grid.3x3.fill"][rawValue] }
    }
    var plan = Plan.one
    var size = 1.0
    var shift = CGSize.zero             // parts of the picture
    var words = ""
    var ink = Color.white
}

/// One face for a banner. Some of Apple's moves show the chest too, cut straight at the bottom: those stand on the
/// lower edge of the picture, and where there is no edge to stand on they fade out instead.
struct Cut {
    let image: UIImage
    let soft: UIImage
    let bust: Bool
    /// The empty part under the chest, of the side.
    let gap: CGFloat
    /// How much of the side the person fills from left to right.
    let wide: CGFloat
    /// How far the head is from the middle, of the side: an arm to the left leaves the head on the right.
    let head: CGFloat

    init(_ image: UIImage) {
        self.image = image
        let n = 128
        var a = [UInt8](repeating: 0, count: n * n)
        a.withUnsafeMutableBytes { raw in
            guard let cg = image.cgImage, let c = CGContext(data: raw.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return }
            c.draw(cg, in: CGRect(x: 0, y: 0, width: n, height: n))
        }
        func filled(_ row: Int) -> Int { a[(row * n)..<((row + 1) * n)].reduce(0) { $0 + ($1 > 100 ? 1 : 0) } }
        let last = (0..<n).last { filled($0) > 0 } ?? n - 1
        bust = filled(max(0, last - 1)) > n * 42 / 100
        gap = CGFloat(n - 1 - last) / CGFloat(n)
        let columns = (0..<n).filter { x in (0..<n).contains { a[$0 * n + x] > 100 } }
        wide = columns.isEmpty ? 1 : CGFloat(columns.last! - columns.first! + 1) / CGFloat(n)
        let first = (0..<n).first { filled($0) > 0 } ?? 0, crown = first..<min(n, first + n / 4)
        var sum = 0, many = 0
        for y in crown { for x in 0..<n where a[y * n + x] > 100 { sum += x; many += 1 } }
        head = many == 0 ? 0 : CGFloat(sum) / CGFloat(many) / CGFloat(n) - 0.5
        guard bust else { soft = image; return }
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        let size = image.size, end = size.height * (1 - gap)
        soft = UIGraphicsImageRenderer(size: size, format: format).image { x in
            image.draw(in: CGRect(origin: .zero, size: size))
            x.cgContext.setBlendMode(.destinationOut)
            let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor.black.withAlphaComponent(0).cgColor, UIColor.black.cgColor] as CFArray, locations: [0, 1])!
            x.cgContext.drawLinearGradient(fade, start: CGPoint(x: 0, y: end * 0.74), end: CGPoint(x: 0, y: end * 0.985), options: .drawsAfterEndLocation)
        }
    }
}

/// The banner itself. All of it is in parts of the picture, so the preview and the saved file are the same drawing.
struct BannerArt: View {
    var look: BannerLook
    var light: AvatarLook
    var faces: [Cut]
    var photo: UIImage?
    var shape: BannerShape
    var width: CGFloat

    private var height: CGFloat { width * shape.h / shape.w }
    private var liveW: CGFloat { width * shape.live.width }
    private var liveH: CGFloat { height * shape.live.height }
    private var hasWords: Bool { !look.words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        ZStack {
            LitBack(look: light, photo: photo, size: CGSize(width: width, height: height))
            if !faces.isEmpty { people }
            if hasWords { words }
        }
        .frame(width: width, height: height)
        .clipped()
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder private var people: some View {
        switch look.plan {
        case .one: one
        case .row: row
        case .loose: loose
        case .pattern: pattern.opacity(hasWords ? 0.3 : 1)
        }
    }

    private func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: width / 2 + (x - 0.5) * liveW + look.shift.width * width, y: height / 2 + (y - 0.5) * liveH + look.shift.height * height)
    }

    /// A chest stands on the lower edge, and can only be pulled further down.
    private func stands(_ face: Cut) -> Bool { face.bust && shape.live.height > 0.8 }
    private func floor(_ face: Cut, _ big: CGFloat) -> CGFloat { height - big / 2 + face.gap * big + 1 + max(0, look.shift.height) * height }

    private var one: some View {
        let face = faces[0], up = stands(face), big = liveH * (up ? 0.93 : 0.88) * look.size, p = at(0.73, 0.52)
        return LitFace(look: light, image: up ? face.image : face.soft, big: big, unit: liveH)
            .position(x: p.x, y: up ? floor(face, big) : p.y)
    }

    /// Side by side with the same space between them, clear of the words and of the profile picture.
    private var row: some View {
        let n = faces.count, middle = CGFloat(n - 1) / 2
        let beside = shape.spot != nil
        let part: CGFloat = hasWords ? 0.52 : (beside ? 0.80 : 0.94)
        let centre: CGFloat = hasWords ? 0.71 : (beside ? 0.59 : 0.5)
        let room: CGFloat = liveW * part
        func far(_ i: Int) -> CGFloat { middle > 0 ? abs(CGFloat(i) - middle) / middle : 0 }
        var bigs: [CGFloat] = []
        for i in 0..<n {
            let near: CGFloat = 1 - 0.12 * far(i), chest: CGFloat = stands(faces[i]) ? 0.88 : 0.80
            bigs.append(liveH * chest * near * CGFloat(look.size))
        }
        func widths() -> [CGFloat] { (0..<n).map { (i: Int) -> CGFloat in bigs[i] * faces[i].wide } }
        var between: CGFloat = liveH * 0.075
        if n > 1 {                                   // too many: closer together first, then smaller
            let all: CGFloat = widths().reduce(0, +)
            let least: CGFloat = -0.22 * all / CGFloat(n), left: CGFloat = (room - all) / CGFloat(n - 1)
            between = min(between, max(least, left))
        }
        let total: CGFloat = widths().reduce(0, +) + between * CGFloat(n - 1)
        let k: CGFloat = min(1, room / total)
        bigs = bigs.map { (one: CGFloat) -> CGFloat in one * k }
        between *= k
        let wide: [CGFloat] = widths()
        var spots: [CGFloat] = [], x: CGFloat = at(centre, 0).x - total * k / 2
        for one in wide { spots.append(x + one / 2); x += one + between }
        return ForEach(0..<n, id: \.self) { i in
            let face = faces[i], up = stands(face)
            LitFace(look: light, image: up ? face.image : face.soft, big: bigs[i], unit: liveH)
                .position(x: spots[i], y: up ? floor(face, bigs[i]) : at(0, 0.52).y)
                .zIndex(Double(1 - far(i)))
        }
    }

    /// Big and small around an empty middle, where the words go.
    private static let places: [(x: CGFloat, y: CGFloat, big: CGFloat, turn: Double)] = [
        (0.86, 0.44, 0.74, 8), (0.14, 0.40, 0.66, -10), (0.70, 0.78, 0.40, -8), (0.30, 0.76, 0.44, 10),
        (0.69, 0.22, 0.34, 12), (0.32, 0.20, 0.32, -14), (0.985, 0.86, 0.42, -6), (0.02, 0.92, 0.40, 9),
    ]
    private var loose: some View {
        ForEach(Self.places.indices, id: \.self) { i in
            let p = Self.places[i]
            LitFace(look: light, image: faces[i % faces.count].soft, big: liveH * p.big * look.size, unit: liveH * p.big)
                .rotationEffect(.degrees(p.turn)).position(at(p.x, p.y))
        }
    }

    /// Leaning rows over the whole picture.
    private var pattern: some View {
        let big = liveH * 0.34 * look.size, sx = big * 1.28, sy = big * 1.2
        let along = CGFloat(0.97815), down = CGFloat(-0.20791)          // twelve degrees up to the right
        var spots: [(id: Int, p: CGPoint, face: Int)] = []
        let middle = CGPoint(x: width / 2 + look.shift.width * width, y: height / 2 + look.shift.height * height)
        let rows = Int(hypot(width, height) / sy / 2) + 2, columns = Int(hypot(width, height) / sx / 2) + 2
        for r in -rows...rows {
            for c in -columns...columns {
                let u = (CGFloat(c) + (r % 2 == 0 ? 0 : 0.5)) * sx, v = CGFloat(r) * sy
                let px: CGFloat = u * along - v * down, py: CGFloat = u * down + v * along
                let p = CGPoint(x: middle.x + px, y: middle.y + py)
                guard p.x > -big, p.y > -big, p.x < width + big, p.y < height + big else { continue }
                spots.append((r * 1000 + c, p, abs(c + 2 * r) % faces.count))
            }
        }
        return ForEach(spots, id: \.id) { one in
            Image(uiImage: faces[one.face].soft).resizable().interpolation(.high).scaledToFit().frame(width: big, height: big)
                .shadow(color: .black.opacity(0.22), radius: big * 0.05, y: big * 0.04)
                .rotationEffect(.degrees(-12)).position(one.p)
        }
    }

    private var words: some View {
        let side = look.plan == .one || look.plan == .row
        return Text(look.words)
            .font(.system(size: liveH * (side ? 0.24 : 0.27), weight: .heavy))
            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.25)
            .foregroundStyle(look.ink)
            .shadow(color: .black.opacity(0.18), radius: liveH * 0.03, y: liveH * 0.012)
            .frame(width: liveW * (side ? 0.40 : look.plan == .loose ? 0.34 : 0.8), height: liveH * 0.6)
            .position(x: width / 2 + (side ? -0.23 : 0) * liveW, y: height / 2 - (shape.spot != nil && side ? 0.06 : 0) * liveH)
    }
}

/// Makes a banner or a header with the Memoji in as many moves as the owner likes.
struct BannerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Model.self) private var model
    @State private var shape = BannerShape.all[0]
    @State private var look = BannerLook()
    @State private var light = AvatarLook()
    @State private var names: [String] = []
    @State private var faces: [String: Cut] = [:]
    @State private var photo: UIImage?
    @State private var guide = true
    @State private var from: CGSize?
    @State private var saving = false
    @State private var said: String?
    @State private var file: URL?

    private static let most = 8
    /// One face uses the move that was picked last.
    private var used: [String] { look.plan == .one ? names.suffix(1) : names }
    private var pictures: [Cut] { used.compactMap { faces[$0] } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                preview
                ScrollView {
                    VStack(spacing: 14) { sizes; plans; moves; words; BackCard(look: $light, photo: $photo, clearable: false); LightCard(look: $light) }
                        .padding(.horizontal, 16).padding(.vertical, 6).padding(.bottom, 24)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("بانر وهيدر")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("احفظ في الصور", systemImage: "square.and.arrow.down") { Task { await save() } }.disabled(pictures.isEmpty || saving) }
            }
            .alert(said ?? "", isPresented: .init(get: { said != nil }, set: { if !$0 { said = nil } })) { Button("تم") {} }
        }
        .task {
            #if DEBUG
            tryLook()
            #endif
            if names.isEmpty {
                for pose in [Pose.wink, .wow, .focus, .calm, .happy] {
                    if let name = pose.moves.first(where: model.reactions.contains), !names.contains(name) { names.append(name) }
                }
                if names.isEmpty { names = Array(model.reactions.prefix(5)) }
            }
            await load()
            #if DEBUG
            if CommandLine.arguments.contains("-try-banner") { await keepTry() }
            #endif
        }
        .onChange(of: names) { Task { await load() } }
    }

    private var preview: some View {
        VStack(spacing: 10) {
            GeometryReader { box in
                BannerArt(look: look, light: light, faces: pictures, photo: photo, shape: shape, width: box.size.width)
                    .overlay { if guide { marks(box.size) } }
                    .overlay { if pictures.isEmpty || saving { ProgressView().controlSize(.large).tint(.white) } }
                    .clipShape(.rect(cornerRadius: 22, style: .continuous))
                    .shadow(color: .black.opacity(0.2), radius: 18, y: 8)
                    .gesture(DragGesture(minimumDistance: 2)
                        .onChanged { drag in
                            let was = from ?? look.shift
                            from = was
                            look.shift = CGSize(width: was.width + drag.translation.width / box.size.width, height: was.height + drag.translation.height / box.size.height)
                        }
                        .onEnded { _ in from = nil })
            }
            .aspectRatio(shape.w / shape.h, contentMode: .fit)
            .environment(\.layoutDirection, .leftToRight)
            Text("اسحب وجهك وين ما تبي").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 10)
        .animation(.snappy, value: shape)
    }

    /// Only on screen, never in the file: the profile picture, or the part that phones show.
    @ViewBuilder private func marks(_ size: CGSize) -> some View {
        if let spot = shape.spot {
            Circle().fill(.black.opacity(0.28)).strokeBorder(.white.opacity(0.9), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                .frame(width: size.width * spot.r * 2, height: size.width * spot.r * 2)
                .position(x: size.width * spot.x, y: size.height).allowsHitTesting(false)
        } else if shape.live.height < 0.8 {
            RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.9), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                .frame(width: size.width * shape.live.width, height: size.height * shape.live.height).allowsHitTesting(false)
        }
    }

    private var sizes: some View {
        ArtCard("المقاس", "aspectratio.fill") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(BannerShape.all) { one in
                        Button { shape = one; look.shift = .zero } label: {
                            Label(one.name, systemImage: one.symbol).font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(height: 44)
                                .foregroundStyle(shape == one ? Color.white : Color.primary)
                                .background(shape == one ? Color.accentColor : Color(.tertiarySystemFill), in: .capsule)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.horizontal, -16)
            if shape.spot != nil { Toggle(isOn: $guide) { Label("وريني مكان الافتار", systemImage: "circle.dashed") } }
            else if shape.live.height < 0.8 { Toggle(isOn: $guide) { Label("وريني اللي يطلع في الجوال", systemImage: "iphone") } }
        }
    }

    private var plans: some View {
        ArtCard("الترتيب", "square.grid.2x2.fill") {
            HStack(spacing: 8) {
                ForEach(BannerLook.Plan.allCases) { one in
                    Button { look.plan = one; look.shift = .zero } label: {
                        VStack(spacing: 6) { Image(systemName: one.symbol).font(.title3); Text(one.name).font(.caption.weight(.semibold)) }
                            .frame(maxWidth: .infinity).frame(height: 62)
                            .foregroundStyle(look.plan == one ? Color.white : Color.primary)
                            .background(look.plan == one ? Color.accentColor : Color(.tertiarySystemFill), in: .rect(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
            }
            ArtSlider("الحجم", "arrow.up.left.and.arrow.down.right", $look.size, 0.5...1.8)
        }
    }

    private var moves: some View {
        ArtCard(look.plan == .one ? "الحركة" : "الحركات، اختر أكثر من وحدة", "face.smiling") {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(model.reactions, id: \.self) { name in
                        Button { pick(name) } label: {
                            MoveThumb(name: name).frame(width: 80, height: 80).background(Color.sky, in: .rect(cornerRadius: 20))
                                .overlay { if used.contains(name) { RoundedRectangle(cornerRadius: 20).strokeBorder(Color.accentColor, lineWidth: 3) } }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Engine.shared.title(forReaction: name))
                        .accessibilityAddTraits(used.contains(name) ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 84).padding(.horizontal, -16)
        }
    }

    private var words: some View {
        ArtCard("الكلام", "textformat") {
            HStack(spacing: 12) {
                TextField("اسمك أو أي كلام", text: $look.words).textFieldStyle(.plain).padding(.horizontal, 14).frame(height: 46)
                    .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 14))
                ColorPicker("لون الكلام", selection: $look.ink, supportsOpacity: false).labelsHidden()
            }
            if let file { ShareLink(item: file) { Label("أرسلها", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large).font(.headline) }
        }
    }

    // MARK: Work

    private func pick(_ name: String) {
        if look.plan == .one { names.removeAll { $0 == name }; names.append(name) }
        else if names.contains(name) { if names.count > 1 { names.removeAll { $0 == name } } }
        else { names.append(name) }
        if names.count > Self.most { names.removeFirst() }
    }

    private func load() async {
        for name in names where faces[name] == nil { if let one = await Faces.shared.move(name) { faces[name] = Cut(one) } }
    }

    /// The same picture with every face drawn again at the size it has in the file.
    private func render() async -> Data? {
        var sharp: [Cut] = []
        for name in used {
            if look.plan != .pattern, let big = await Faces.shared.big(name, side: look.plan == .one ? 2048 : 1024) { sharp.append(Cut(big)) }
            else if let small = faces[name] { sharp.append(small) }
        }
        let art = ImageRenderer(content: BannerArt(look: look, light: light, faces: sharp, photo: photo, shape: shape, width: shape.w / 2))
        art.scale = 2
        art.isOpaque = true
        guard let image = art.uiImage, let data = image.pngData() else { return nil }
        return data.count > 4_800_000 ? image.jpegData(compressionQuality: 0.95) : data      // the apps refuse heavier files
    }

    private func save() async {
        saving = true
        defer { saving = false }
        guard let data = await render() else { said = "ما قدرت أرسم الصورة"; return }
        let url = URL.temporaryDirectory.appending(path: data.starts(with: [0xFF, 0xD8]) ? "Alike-banner.jpg" : "Alike-banner.png")
        try? data.write(to: url, options: .atomic)
        file = url
        said = await Gallery.keep(data)
    }

    #if DEBUG
    /// The simulator run looks at each layout, and at the full size file.
    private func tryLook() {
        guard let i = CommandLine.arguments.firstIndex(of: "-try-banner"), let n = Int(CommandLine.arguments[i + 1]) else { return }
        look.plan = [.one, .row, .loose, .pattern, .row][n]
        shape = BannerShape.all[[1, 0, 2, 0, 3][n]]
        light.back = AvatarLook.backs[[11, 0, 8, 5, 9][n]]
        light.light = [.night, .soft, .studio, .soft, .rim][n]
        if n != 3 { look.words = n == 2 ? "أهلا" : "" }
        if n == 4 { look.words = "Alike" }
    }
    private func keepTry() async {
        let n = CommandLine.arguments[CommandLine.arguments.firstIndex(of: "-try-banner")! + 1]
        try? await render()?.write(to: URL.documentsDirectory.appending(path: "banner-\(n).png"))
    }
    #endif
}

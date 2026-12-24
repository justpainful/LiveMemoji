import SwiftUI
import Photos
import PhotosUI
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

/// Saves a picture to the owner's photos, asking only to add.
func keepInPhotos(_ data: Data, video: Bool = false) async -> Bool {
    guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { return false }
    let url = URL.temporaryDirectory.appending(path: "keep-\(UUID().uuidString).\(video ? "mp4" : "png")")
    guard (try? data.write(to: url)) != nil else { return false }
    return (try? await PHPhotoLibrary.shared().performChanges {
        if video { PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: nil) }
        else { PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: url, options: nil) }
    }) != nil
}

/// A close button and a title, the same on every page here.
private struct Framed<Inside: View>: View {
    @Environment(\.dismiss) private var dismiss
    var title: String
    @ViewBuilder var inside: () -> Inside
    var body: some View {
        NavigationStack {
            inside()
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق", systemImage: "xmark") { dismiss() } } }
        }
    }
}

// MARK: Lock screen pictures

struct WallpaperView: View {
    @State private var faces = FaceSet()
    @State private var colour = 1
    @State private var said: String?
    private let colours: [[Color]] = [[Color(hex: 0x0A5FC4), Color(hex: 0x041A3A)], [Color(hex: 0x7A1424), Color(hex: 0x12060A)], [Color(hex: 0x2FB35A), Color(hex: 0x06210F)], [Color(hex: 0xF4C20D), Color(hex: 0x6B4A00)], [Color(hex: 0x2C2C2E), .black]]

    var body: some View {
        Framed(title: "خلفيات شاشة القفل") {
            ScrollView {
                VStack(spacing: 18) {
                    art.frame(width: 240, height: 520).clipShape(.rect(cornerRadius: 34)).overlay(alignment: .top) {
                        VStack(spacing: 0) {
                            Text(Date.now, format: .dateTime.weekday(.wide).day().month()).font(.system(size: 12, weight: .semibold))
                            Text(Date.now, format: .dateTime.hour().minute()).font(.system(size: 58, weight: .semibold))
                        }
                        .foregroundStyle(.white.opacity(0.9)).padding(.top, 36)
                    }
                    HStack(spacing: 14) {
                        ForEach(colours.indices, id: \.self) { i in
                            Circle().fill(LinearGradient(colors: colours[i], startPoint: .top, endPoint: .bottom)).frame(width: 34, height: 34)
                                .padding(4).overlay(Circle().strokeBorder(.primary, lineWidth: colour == i ? 2.5 : 0))
                                .onTapGesture { withAnimation(.snappy) { colour = i } }
                        }
                    }
                    Button { Task { await save() } } label: { Label("احفظها بالصور", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity) }
                        .buttonStyle(.glassProminent).controlSize(.extraLarge).font(.headline)
                    Text(said ?? "بعدها من الإعدادات، الخلفية، اختر الصورة. وجهك يطلع ورا الساعة لحاله.").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(20)
            }
        }
        .task { await faces.load([.whatever], side: 1400) }
    }

    private var art: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: colours[colour], startPoint: .center, endPoint: .bottom)
            if let face = faces[.whatever] { face.resizable().scaledToFit().offset(y: 40) } else { ProgressView() }
        }
    }

    private func save() async {
        let renderer = ImageRenderer(content: art.frame(width: 430, height: 932))
        renderer.scale = 3
        guard let data = renderer.uiImage?.pngData() else { return }
        said = await keepInPhotos(data) ? "انحفظت ✓ من الإعدادات، الخلفية، اختر الصورة." : "ما عندي إذن للصور"
    }
}

// MARK: GIFs

/// The live face, recorded for two seconds while it reacts, kept as a GIF that loops.
struct GifView: View {
    @Environment(Model.self) private var model
    @State private var made: [URL] = []
    @State private var busy = false
    private let feels: [(String, Sticker)] = [("يموت ضحك", .laugh), ("يطنز", .joking), ("ما يبي يشوف", .peek), ("يرسل بوسة", .kiss), ("يفكر", .hmm), ("كلمني", .call)]

    var body: some View {
        Framed(title: "GIFs") {
            ScrollView {
                VStack(spacing: 16) {
                    MemojiStage().frame(height: 280).background(LinearGradient(colors: [Color(hex: 0x64D2FF), Color(hex: 0x0A84FF)], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 26))
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(feels, id: \.0) { title, sticker in
                            Button(title) { Task { await make(title, sticker) } }.buttonStyle(.glass).controlSize(.large).disabled(busy)
                        }
                    }
                    if busy { ProgressView("أسجله…") }
                    ForEach(made, id: \.self) { url in
                        ShareLink(item: url) { Label(url.deletingPathExtension().lastPathComponent, systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(.glassProminent)
                    }
                }
                .padding(20)
            }
        }
        .onAppear { model.awake(true) }
    }

    private func make(_ title: String, _ sticker: Sticker) async {
        guard let view = Engine.shared.view, let name = sticker.name(in: model.reactions) else { return }
        busy = true
        defer { busy = false }
        model.react(name)
        var frames: [CGImage] = []
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let side = min(view.bounds.width, view.bounds.height), box = CGRect(x: (view.bounds.width - side) / 2, y: (view.bounds.height - side) / 2, width: side, height: side)
        for _ in 0..<30 {
            let shot = UIGraphicsImageRenderer(size: CGSize(width: 320, height: 320), format: format).image { c in
                UIColor(red: 0.04, green: 0.52, blue: 1, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 320, height: 320))
                c.cgContext.scaleBy(x: 320 / side, y: 320 / side); c.cgContext.translateBy(x: -box.minX, y: -box.minY)
                view.drawHierarchy(in: view.bounds, afterScreenUpdates: false)
            }
            if let cg = shot.cgImage { frames.append(cg) }
            try? await Task.sleep(for: .milliseconds(66))
        }
        let url = URL.temporaryDirectory.appending(path: "Alike \(title).gif")
        guard let out = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, frames.count, nil) else { return }
        CGImageDestinationSetProperties(out, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for f in frames { CGImageDestinationAddImage(out, f, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.066]] as CFDictionary) }
        if CGImageDestinationFinalize(out) { made.insert(url, at: 0) }
    }
}

// MARK: Film of the month

/// Every day of the month with a mood, one after another with its face, made into a short video.
struct MonthFilmView: View {
    @Environment(Store.self) private var store
    @State private var film: URL?
    @State private var busy = false

    private var days: [(String, Mood)] {
        let prefix = String(Day.key(.now).prefix(8))
        return store.life.moods.filter { $0.key.hasPrefix(prefix) }.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    var body: some View {
        Framed(title: "فيلم الشهر") {
            ScrollView {
                VStack(spacing: 16) {
                    let all = days
                    Text(all.isEmpty ? "سجل مزاجك كل يوم، وآخر الشهر يصير عندك فيلم" : "\(all.count) يوم مسجل هالشهر").foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(all, id: \.0) { day, mood in
                                VStack(spacing: 4) { Face(pose: mood.pose).frame(width: 64, height: 64); Text(String(day.suffix(2))).font(.caption.weight(.bold)) }
                                    .padding(8).background(mood.colour.opacity(0.3), in: .rect(cornerRadius: 16))
                            }
                        }
                    }
                    Button { Task { await make() } } label: { Label(busy ? "أسويه…" : "سو الفيلم", systemImage: "film.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(.glassProminent).controlSize(.extraLarge).font(.headline).disabled(busy || all.isEmpty)
                    if let film { ShareLink(item: film) { Label("أرسل الفيلم", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(.glass).controlSize(.extraLarge) }
                }
                .padding(20)
            }
        }
    }

    @MainActor private func frame(_ day: String, _ mood: Mood) -> CGImage? {
        let art = ZStack {
            LinearGradient(colors: [mood.colour, .black], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 18) {
                Text(day.suffix(2)).font(.system(size: 90, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(0.9))
                Face(pose: mood.pose).frame(width: 520, height: 520)
                Text(mood.name).font(.system(size: 56, weight: .bold)).foregroundStyle(.white)
            }
        }
        .frame(width: 720, height: 1280)
        let renderer = ImageRenderer(content: art); renderer.scale = 1
        return renderer.cgImage
    }

    private func make() async {
        busy = true
        defer { busy = false }
        let url = URL.temporaryDirectory.appending(path: "Alike \(Day.months[Day.calendar.component(.month, from: .now) - 1]).mp4")
        try? FileManager.default.removeItem(at: url)
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 720, AVVideoHeightKey: 1280])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB, kCVPixelBufferWidthKey as String: 720, kCVPixelBufferHeightKey as String: 1280])
        writer.add(input)
        writer.startWriting(); writer.startSession(atSourceTime: .zero)
        var t = 0
        for (day, mood) in days {
            guard let image = frame(day, mood), let pool = adaptor.pixelBufferPool else { continue }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let buffer else { continue }
            CVPixelBufferLockBaseAddress(buffer, [])
            let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: 720, height: 1280, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue)
            ctx?.draw(image, in: CGRect(x: 0, y: 0, width: 720, height: 1280))
            CVPixelBufferUnlockBaseAddress(buffer, [])
            while !input.isReadyForMoreMediaData { try? await Task.sleep(for: .milliseconds(10)) }
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(t), timescale: 10))
            t += 7                                                   // each day for 0.7 seconds
        }
        input.markAsFinished()
        await writer.finishWriting()
        if writer.status == .completed { film = url }
    }
}

// MARK: Group photo

struct GroupPhotoView: View {
    @Environment(Store.self) private var store
    @State private var picked: Set<UUID> = []
    @State private var pictures: [UUID: UIImage] = [:]
    @State private var mine: UIImage?
    @State private var file: URL?

    var body: some View {
        Framed(title: "صورة مع الشلة") {
            ScrollView {
                VStack(spacing: 16) {
                    art.frame(height: 330).clipShape(.rect(cornerRadius: 28))
                    if store.friends.isEmpty {
                        Text("أضف ربعك من صفحة شلتي، وبعدها تطلعون بصورة وحدة").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(store.friends) { one in
                                VStack(spacing: 5) {
                                    Image(uiImage: UIImage(data: one.picture) ?? UIImage()).resizable().scaledToFill().frame(width: 54, height: 54).clipShape(.circle)
                                        .opacity(picked.contains(one.id) ? 1 : 0.45)
                                        .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: picked.contains(one.id) ? 2.5 : 0).padding(-4))
                                    Text(one.name).font(.caption.weight(.semibold))
                                }
                                .onTapGesture { withAnimation(.snappy) { if picked.contains(one.id) { picked.remove(one.id) } else if picked.count < 5 { picked.insert(one.id) } } }
                            }
                        }
                        .padding(6)
                    }
                    Button { file = pictureFile(art.frame(height: 330), name: "الشلة", width: 360) } label: { Label("صورنا", systemImage: "camera.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(.glassProminent).controlSize(.extraLarge).font(.headline)
                    if let file { ShareLink(item: file) { Label("أرسلها", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(.glass).controlSize(.extraLarge) }
                }
                .padding(20)
            }
        }
        .task {
            let known = Engine.shared.reactions, smile = Sticker.laugh.name(in: known) ?? known.first ?? ""
            mine = await Faces.shared.big(smile, side: 700)
            for one in store.friends { if let m = one.memoji { pictures[one.id] = await Faces.shared.big(smile, of: m, side: 600) } }
        }
    }

    private var art: some View {
        let friends = store.friends.filter { picked.contains($0.id) }
        return ZStack(alignment: .bottom) {
            RadialGradient(colors: [Color(hex: 0x3D8EF0), Color(hex: 0x061C3D)], center: .top, startRadius: 20, endRadius: 400)
            HStack(spacing: -40) {
                ForEach(Array(friends.prefix(2))) { face($0, small: true) }
                if let mine { Image(uiImage: mine).resizable().scaledToFit().frame(height: 250).zIndex(3) }
                ForEach(Array(friends.dropFirst(2))) { face($0, small: true) }
            }
            .padding(.bottom, 8)
        }
    }

    private func face(_ one: Friend, small: Bool) -> some View {
        Group {
            if let picture = pictures[one.id] ?? UIImage(data: one.picture) { Image(uiImage: picture).resizable().scaledToFit() }
        }
        .frame(height: small ? 200 : 250)
    }
}

// MARK: Inside your photo

/// Puts the face inside one of the owner's photos: move it, size it, and match the photo's light.
struct InPhotoView: View {
    @State private var item: PhotosPickerItem?
    @State private var photo: UIImage?
    @State private var faces = FaceSet()
    @State private var place = CGSize.zero
    @State private var moving = CGSize.zero
    @State private var size = 1.0
    @State private var light = 0.0
    @State private var shadow = true
    @State private var file: URL?

    var body: some View {
        Framed(title: "داخل صورتك") {
            ScrollView {
                VStack(spacing: 16) {
                    art(interactive: true).frame(width: 340, height: 440).clipShape(.rect(cornerRadius: 24))
                    PhotosPicker(selection: $item, matching: .images) { Label(photo == nil ? "اختر صورة" : "صورة ثانية", systemImage: "photo.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(.glass).controlSize(.large)
                    VStack(spacing: 10) {
                        HStack { Image(systemName: "sun.max.fill"); Slider(value: $light, in: -0.4...0.3) }
                        HStack { Image(systemName: "plus.magnifyingglass"); Slider(value: $size, in: 0.4...2) }
                        Toggle("ظل تحته", isOn: $shadow)
                    }
                    .card()
                    Button { file = pictureFile(art(interactive: false).frame(height: 440), name: "داخل صورتي", width: 340) } label: { Label("احفظ الصورة", systemImage: "checkmark").frame(maxWidth: .infinity) }
                        .buttonStyle(.glassProminent).controlSize(.extraLarge).font(.headline).disabled(photo == nil)
                    if let file { ShareLink(item: file) { Label("أرسلها", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(.glass).controlSize(.extraLarge) }
                }
                .padding(20)
            }
        }
        .task { await faces.load([.call], side: 900) }
        .onChange(of: item) { Task { if let data = try? await item?.loadTransferable(type: Data.self) { photo = UIImage(data: data) } } }
    }

    private func art(interactive: Bool) -> some View {
        ZStack {
            if let photo { Image(uiImage: photo).resizable().scaledToFill() } else { Color(.secondarySystemBackground).overlay(Image(systemName: "photo").font(.largeTitle).foregroundStyle(.secondary)) }
            if let face = faces[.call] {
                face.resizable().scaledToFit().frame(width: 200 * size)
                    .brightness(light)
                    .shadow(color: .black.opacity(shadow ? 0.55 : 0), radius: 14, x: -8, y: 16)
                    .offset(x: place.width + moving.width, y: place.height + moving.height)
                    .gesture(DragGesture().onChanged { moving = $0.translation }.onEnded { place.width += $0.translation.width; place.height += $0.translation.height; moving = .zero }, including: interactive ? .all : .none)
            }
        }
        .clipped()
    }
}

// MARK: In your room

/// The camera with the face standing in the room: drag and pinch to place it, then take the picture.
struct RoomCameraView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var camera = RoomCamera()
    @State private var faces = FaceSet()
    @State private var pose = 0
    @State private var place = CGSize.zero
    @State private var moving = CGSize.zero
    @State private var size = 1.0
    @State private var pinch = 1.0
    @State private var said: String?
    private let poses: [(String, Sticker)] = [("يسلم", .call), ("يضحك", .laugh), ("يرقص", .joking), ("يجلس", .whatever), ("ينام", Sticker(word: "ينام", names: ["sleeping_face", "yawn"], hints: ["sleep", "yawn"]))]

    var body: some View {
        ZStack {
            CameraLayer(session: camera.session).ignoresSafeArea()
            if let face = faces[poses[pose].1] {
                face.resizable().scaledToFit().frame(width: 260 * size * pinch)
                    .shadow(color: .black.opacity(0.5), radius: 16, y: 20)
                    .offset(x: place.width + moving.width, y: place.height + moving.height)
                    .gesture(DragGesture().onChanged { moving = $0.translation }.onEnded { place.width += $0.translation.width; place.height += $0.translation.height; moving = .zero })
                    .simultaneousGesture(MagnifyGesture().onChanged { pinch = $0.magnification }.onEnded { size = max(0.3, min(3, size * $0.magnification)); pinch = 1 })
            }
            VStack {
                HStack {
                    Button { dismiss() } label: { Image(systemName: "chevron.down").frame(width: 44, height: 44) }.buttonStyle(.glass).buttonBorderShape(.circle)
                    Spacer()
                    Text(said ?? "اسحبه عشان تحركه، وقرب بإصبعين").font(.subheadline.weight(.semibold)).padding(.horizontal, 14).padding(.vertical, 9).glassEffect()
                    Spacer()
                }
                Spacer()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(poses.indices, id: \.self) { i in
                            Text(poses[i].0).font(.subheadline.weight(.semibold)).padding(.horizontal, 14).padding(.vertical, 9)
                                .background(pose == i ? AnyShapeStyle(.white) : AnyShapeStyle(.black.opacity(0.5)), in: .capsule).foregroundStyle(pose == i ? .black : .white)
                                .onTapGesture { withAnimation(.snappy) { pose = i } }
                        }
                    }
                    .padding(.horizontal, 20)
                }
                Button { Task { await shoot() } } label: { Circle().fill(.white).frame(width: 64, height: 64).padding(6).overlay(Circle().strokeBorder(.white, lineWidth: 4)) }
                    .padding(.vertical, 12)
            }
            .padding(.horizontal, 16)
        }
        .task { camera.start(); await faces.load(poses.map(\.1), side: 900) }
        .onDisappear { camera.stop() }
    }

    private func shoot() async {
        guard let still = await camera.photo(), let face = faces.pictures[poses[pose].1.word] else { return }
        let bounds = UIScreen.main.bounds, scale = still.size.width / bounds.width
        let picture = UIGraphicsImageRenderer(size: still.size).image { _ in
            still.draw(at: .zero)
            let w = 260 * size * scale, h = w * face.size.height / face.size.width
            let center = CGPoint(x: still.size.width / 2 + place.width * scale, y: still.size.height / 2 + place.height * scale)
            face.draw(in: CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h))
        }
        if let data = picture.pngData() { said = await keepInPhotos(data) ? "انحفظت بالصور ✓" : "ما عندي إذن للصور" }
    }
}

/// The back camera, for the room picture.
@MainActor @Observable final class RoomCamera {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private var waiting: CheckedContinuation<UIImage?, Never>?
    private var delegate: Catcher?

    func start() {
        guard session.inputs.isEmpty, let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back), let input = try? AVCaptureDeviceInput(device: device) else { return }
        session.beginConfiguration()
        session.sessionPreset = .photo
        if session.canAddInput(input) { session.addInput(input) }
        if session.canAddOutput(output) { session.addOutput(output) }
        session.commitConfiguration()
        let s = session
        Task.detached { s.startRunning() }
    }
    func stop() { let s = session; Task.detached { s.stopRunning() } }

    func photo() async -> UIImage? {
        await withCheckedContinuation { go in
            let catcher = Catcher { image in go.resume(returning: image) }
            delegate = catcher
            output.capturePhoto(with: AVCapturePhotoSettings(), delegate: catcher)
        }
    }

    private final class Catcher: NSObject, AVCapturePhotoCaptureDelegate {
        let done: (UIImage?) -> Void
        init(_ done: @escaping (UIImage?) -> Void) { self.done = done }
        func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
            done(photo.fileDataRepresentation().flatMap(UIImage.init(data:)))
        }
    }
}

private struct CameraLayer: UIViewRepresentable {
    var session: AVCaptureSession
    func makeUIView(context: Context) -> Preview { let v = Preview(); v.preview.session = session; v.preview.videoGravity = .resizeAspectFill; return v }
    func updateUIView(_ v: Preview, context: Context) {}
    final class Preview: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}

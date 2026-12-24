import SwiftUI

/// One sticker: a word over one of Apple's reactions. Apple's names can change, so each looks for the first one that is there.
struct Sticker: Identifiable, Hashable {
    var word: String
    var names: [String]
    var hints: [String]
    var id: String { word }

    func name(in known: [String]) -> String? {
        names.first(where: known.contains) ?? known.first { one in hints.contains { one.contains($0) } }
    }

    enum Group: String, CaseIterable, Identifiable {
        case today = "اليوم", show = "المسلسل", school = "المدرسة", friends = "الشلة"
        var id: Self { self }
        var all: [Sticker] {
            switch self {
            case .today: [.really, .laugh, .call, .peek, .kiss, .secret, .whatever, .hmm, .joking]
            case .show: [Sticker(word: "لا تحرقها", names: ["see_no_evil_monkey", "see_no_evil"], hints: ["see_no", "peek"]),
                         Sticker(word: "الحلقة نار", names: ["star_struck", "fire"], hints: ["star", "fire"]),
                         Sticker(word: "متى الجاية؟", names: ["thinking_face"], hints: ["think"]),
                         Sticker(word: "صدمة", names: ["face_screaming_in_fear", "exploding_head", "surprise"], hints: ["scream", "explod", "surpris"]),
                         .laugh, .secret]
            case .school: [Sticker(word: "متى الفسحة؟", names: ["thinking_face"], hints: ["think"]),
                           Sticker(word: "ذاكرت؟", names: ["one_raised_eyebrow", "face_with_raised_eyebrow"], hints: ["eyebrow"]),
                           Sticker(word: "نجحت!", names: ["partying_face", "big_happy"], hints: ["party", "happy"]),
                           Sticker(word: "تعبت", names: ["yawn", "sleeping_face"], hints: ["yawn", "sleep"]),
                           .hmm, .whatever]
            case .friends: [Sticker(word: "وينكم؟", names: ["face_with_monocle", "thinking_face"], hints: ["monocle", "think"]),
                            Sticker(word: "جاي", names: ["thumbs_up", "ok_hand"], hints: ["thumb", "ok"]),
                            Sticker(word: "يلا", names: ["big_happy", "smiling_face_with_open_mouth_and_smiling_eyes"], hints: ["happy"]),
                            .call, .laugh, .kiss]
            }
        }
    }

    static let really = Sticker(word: "جد؟", names: ["one_raised_eyebrow", "face_with_raised_eyebrow"], hints: ["eyebrow"])
    static let laugh = Sticker(word: "هههههه", names: ["face_with_tears_of_joy", "tears_of_joy", "rolling_on_the_floor_laughing"], hints: ["joy", "laugh"])
    static let call = Sticker(word: "كلمني", names: ["call_me_hand", "call_me"], hints: ["call"])
    static let peek = Sticker(word: "ما شفت شي", names: ["see_no_evil_monkey", "see_no_evil", "peeking"], hints: ["see_no", "peek"])
    static let kiss = Sticker(word: "يا حلو", names: ["face_throwing_a_kiss", "kissing_heart"], hints: ["kiss"])
    static let secret = Sticker(word: "سر بيننا", names: ["shushing_face"], hints: ["shush"])
    static let whatever = Sticker(word: "عادي", names: ["smirking_face", "smirk"], hints: ["smirk"])
    static let hmm = Sticker(word: "امم", names: ["thinking_face"], hints: ["think"])
    static let joking = Sticker(word: "امزح", names: ["winking_face_with_tongue", "wink"], hints: ["tongue", "wink"])
}

/// Stickers made from the owner's face: a white edge round the face and a word on it, 512 by 512 like WhatsApp's.
enum StickerArt {
    static let side: CGFloat = 512

    static func make(_ face: UIImage, word: String) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            let inset: CGFloat = 26, box = CGRect(x: inset, y: inset - 6, width: side - inset * 2, height: side - inset * 2)
            let white = face.withTintColor(.white, renderingMode: .alwaysOriginal)
            for step in 0..<24 {                                          // the white edge, drawn round the face
                let a = Double(step) / 24 * .pi * 2
                white.draw(in: box.offsetBy(dx: cos(a) * 9, dy: sin(a) * 9))
            }
            face.draw(in: box)
            let shadow = NSShadow()
            shadow.shadowColor = UIColor.black.withAlphaComponent(0.9)
            shadow.shadowBlurRadius = 7
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            let words = NSAttributedString(string: word, attributes: [
                .font: UIFont.systemFont(ofSize: 66, weight: .heavy),
                .foregroundColor: UIColor.white,
                .shadow: shadow,
                .paragraphStyle: style,
            ])
            let height = words.boundingRect(with: CGSize(width: side, height: side), options: .usesLineFragmentOrigin, context: nil).height
            let place = CGRect(x: 0, y: side - height - 18, width: side, height: height)
            for _ in 0..<3 { words.draw(in: place) }                   // the shadow adds up into a soft dark edge
        }
    }

    /// Kept as files so they can be shared together.
    static func file(_ picture: UIImage, _ word: String, _ group: Sticker.Group) -> URL? {
        let folder = URL.temporaryDirectory.appending(path: "stickers")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "Alike \(group.rawValue) \(word).png")
        guard let data = picture.pngData(), (try? data.write(to: url, options: .atomic)) != nil else { return nil }
        return url
    }
}

struct StickersView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Model.self) private var model
    @State private var group = Sticker.Group.today
    @State private var made: [String: UIImage] = [:]
    @State private var files: [URL] = []
    @State private var copied: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Text("ملصقات من وجهك، تتجدد مع طقمك").font(.subheadline).foregroundStyle(.secondary)
                    Picker("المجموعة", selection: $group) { ForEach(Sticker.Group.allCases) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 10) {
                        ForEach(Array(group.all.enumerated()), id: \.element) { index, one in
                            cell(one, tilt: index.isMultiple(of: 2) ? -3 : 3)
                        }
                    }
                    if !files.isEmpty {
                        ShareLink(items: files) { Label("أرسلها كلها", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                            .buttonStyle(.glassProminent).tint(.green).controlSize(.extraLarge).font(.headline)
                    }
                    Text("اضغط على أي ملصق ينسخ، والصقه في واتساب.").font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 20).padding(.bottom, 20)
            }
            .navigationTitle("ملصقاتي")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق", systemImage: "xmark") { dismiss() } } }
            .overlay(alignment: .bottom) {
                if let copied {
                    Label("نسخت \(copied)", systemImage: "checkmark.circle.fill").font(.headline).padding(.horizontal, 18).padding(.vertical, 12)
                        .glassEffect().padding(.bottom, 24).transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: copied)
            .task(id: group) { await draw() }
        }
    }

    private func cell(_ one: Sticker, tilt: Double) -> some View {
        Button { copy(one) } label: {
            ZStack {
                if let picture = made[one.word] { Image(uiImage: picture).resizable().scaledToFit().transition(.scale.combined(with: .opacity)) }
                else { ProgressView() }
            }
            .frame(height: 112)
            .rotationEffect(.degrees(tilt))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(one.word)
    }

    private func draw() async {
        files = []
        let known = model.reactions
        var urls: [URL] = []
        for one in group.all {
            if Task.isCancelled { return }
            if made[one.word] == nil, let name = one.name(in: known) ?? known.first, let face = await Faces.shared.big(name, side: 512) {
                withAnimation(.snappy) { made[one.word] = StickerArt.make(face, word: one.word) }
            }
            if let picture = made[one.word], let url = StickerArt.file(picture, one.word, group) { urls.append(url) }
        }
        files = urls
    }

    private func copy(_ one: Sticker) {
        guard let picture = made[one.word], let data = picture.pngData() else { return }
        UIPasteboard.general.setData(data, forPasteboardType: "public.png")
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        copied = one.word
        Task { try? await Task.sleep(for: .seconds(1.6)); if copied == one.word { copied = nil } }
    }
}

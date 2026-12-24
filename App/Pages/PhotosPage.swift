import SwiftUI

/// Everything made from the owner's face, in three groups: pictures, moving ones, and ones for the screen and accounts.
struct PhotosPage: View {
    @State private var sheet: Sheet?

    enum Sheet: String, Identifiable { case stickers, selfie, group, inPhoto, room, booth, comic, occasion, talk, gif, month, player, wallpaper, avatar, banner, model; var id: Self { self } }

    private struct Item: Identifiable {
        var title: String, detail: String, symbol: String, colour: Color, sheet: Sheet
        var id: Sheet { sheet }
    }

    private let pictures = [
        Item(title: "ملصقاتي", detail: "وجهك بكلمة، جاهز لواتساب", symbol: "face.smiling.inverse", colour: .green, sheet: .stickers),
        Item(title: "سيلفي لاثنين", detail: "أنت وواحد ثاني بصورة وحدة", symbol: "camera.fill", colour: .blue, sheet: .selfie),
        Item(title: "صورة مع الشلة", detail: "أنت وربعك بصورة وحدة", symbol: "person.3.fill", colour: .orange, sheet: .group),
        Item(title: "داخل صورتك", detail: "حط وجهك داخل أي صورة", symbol: "photo.fill", colour: .mint, sheet: .inPhoto),
        Item(title: "شخصيتك في غرفتك", detail: "الكاميرا ووجهك واقف عندك", symbol: "camera.viewfinder", colour: .cyan, sheet: .room),
        Item(title: "كشك الصور", detail: "4 صور بشريط واحد", symbol: "photo.stack.fill", colour: .pink, sheet: .booth),
        Item(title: "كوميك", detail: "قصة من يومك بفقاعات كلام", symbol: "bubble.left.and.bubble.right.fill", colour: .yellow, sheet: .comic),
        Item(title: "بطاقات المناسبات", detail: "عيد ميلاد، نجاح، عيد، شكرًا", symbol: "gift.fill", colour: .red, sheet: .occasion),
    ]
    private let moving = [
        Item(title: "فيديو بصوتك", detail: "وجهك يقلدك ويتكلم بصوتك", symbol: "waveform", colour: .indigo, sheet: .talk),
        Item(title: "GIFs", detail: "وجهك يتحرك بلوب", symbol: "sparkles", colour: .blue, sheet: .gif),
        Item(title: "فيلم الشهر", detail: "أيام شهرك بوجهك", symbol: "film.fill", colour: .red, sheet: .month),
    ]
    private let screen = [
        Item(title: "خلفيات شاشة القفل", detail: "وجهك ورا الساعة", symbol: "iphone", colour: Color(hex: 0x7A1424), sheet: .wallpaper),
        Item(title: "بطاقة اللاعب", detail: "أرقامك من أيامك، وتلمع إذا ميلت الجوال", symbol: "crown.fill", colour: Color(hex: 0xC9A24A), sheet: .player),
        Item(title: "صورة افتار", detail: "لحساباتك", symbol: "person.crop.square.fill", colour: .orange, sheet: .avatar),
        Item(title: "بانر وهيدر", detail: "لتويتر ويوتيوب", symbol: "rectangle.fill.on.rectangle.angled.fill", colour: .purple, sheet: .banner),
        Item(title: "مجسم للكمبيوتر", detail: "ملف ثلاثي الأبعاد", symbol: "rotate.3d.fill", colour: .teal, sheet: .model),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    group("صور", pictures)
                    group("متحركة", moving)
                    group("لشاشتك وحساباتك", screen)
                }
                .padding(.horizontal, 20).padding(.bottom, 24)
            }
            .navigationTitle("صوري")
            .sheet(item: $sheet) { which in
                switch which {
                case .stickers: StickersView()
                case .selfie: SelfieView()
                case .booth: BoothView()
                case .comic: ComicView()
                case .occasion: OccasionView()
                case .player: PlayerCardView()
                case .talk: TalkView()
                case .gif: GifView()
                case .month: MonthFilmView()
                case .group: GroupPhotoView()
                case .inPhoto: InPhotoView()
                case .room: RoomCameraView()
                case .wallpaper: WallpaperView()
                case .avatar: AvatarView()
                case .banner: BannerView()
                case .model: ModelView()
                }
            }
        }
        .task {
            let said = CommandLine.arguments
            if let i = said.firstIndex(of: "-make"), i + 1 < said.count, let which = Sheet(rawValue: said[i + 1]) { try? await Task.sleep(for: .seconds(3)); sheet = which }
            if said.contains("-stickers") { try? await Task.sleep(for: .seconds(3)); sheet = .stickers }
        }
    }

    private func group(_ title: String, _ items: [Item]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 4)
            VStack(spacing: 0) {
                ForEach(items) { one in
                    Button { sheet = one.sheet } label: { row(one) }.buttonStyle(.plain)
                    if one.id != items.last?.id { Divider().padding(.leading, 62) }
                }
            }
            .card()
        }
    }

    private func row(_ one: Item) -> some View {
        HStack(spacing: 13) {
            Image(systemName: one.symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(one.colour.gradient, in: .rect(cornerRadius: 11))
                .symbolEffect(.bounce, value: sheet == one.sheet)
            VStack(alignment: .leading, spacing: 2) {
                Text(one.title).font(.headline)
                Text(one.detail).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
    }
}

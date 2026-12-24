import SwiftUI

/// Everything made from the owner's face, in three groups: pictures, moving ones, and ones for the screen and accounts.
struct PhotosPage: View {
    @State private var sheet: Sheet?

    enum Sheet: String, Identifiable { case stickers, selfie, avatar, banner, model; var id: Self { self } }

    private struct Item: Identifiable {
        var title: String, detail: String, symbol: String, colour: Color, sheet: Sheet
        var id: Sheet { sheet }
    }

    private let pictures = [
        Item(title: "ملصقاتي", detail: "وجهك بكلمة، جاهز لواتساب", symbol: "face.smiling.inverse", colour: .green, sheet: .stickers),
        Item(title: "سيلفي لاثنين", detail: "أنت وواحد ثاني بصورة وحدة", symbol: "camera.fill", colour: .blue, sheet: .selfie),
    ]
    private let screen = [
        Item(title: "صورة افتار", detail: "لحساباتك", symbol: "person.crop.square.fill", colour: .orange, sheet: .avatar),
        Item(title: "بانر وهيدر", detail: "لتويتر ويوتيوب", symbol: "rectangle.fill.on.rectangle.angled.fill", colour: .purple, sheet: .banner),
        Item(title: "مجسم للكمبيوتر", detail: "ملف ثلاثي الأبعاد", symbol: "rotate.3d.fill", colour: .teal, sheet: .model),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    group("صور", pictures)
                    group("لشاشتك وحساباتك", screen)
                }
                .padding(.horizontal, 20).padding(.bottom, 24)
            }
            .navigationTitle("صوري")
            .sheet(item: $sheet) { which in
                switch which {
                case .stickers: StickersView()
                case .selfie: SelfieView()
                case .avatar: AvatarView()
                case .banner: BannerView()
                case .model: ModelView()
                }
            }
        }
        .task {
            if CommandLine.arguments.contains("-stickers") { try? await Task.sleep(for: .seconds(3)); sheet = .stickers }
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

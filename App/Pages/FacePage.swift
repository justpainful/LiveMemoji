import SwiftUI
import WidgetKit

struct FacePage: View {
    @Environment(Model.self) private var model
    @Environment(Store.self) private var store
    @State private var sheet: Sheet?
    @State private var watching = false
    @State private var panel = false

    enum Sheet: Identifiable { case moves, widgets, report, maker, faces, avatar, banner, selfie, model, stickers, wallpaper, mood, study, group, film, talk, outfits; var id: Self { self } }

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            VStack(spacing: 18) {
                stage
                Text(model.problem ?? store.life.words(.now))
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .contentTransition(.opacity)
                    .padding(.horizontal, 20).padding(.vertical, 12)
                    .glassEffect()
                    .padding(.horizontal, 24)
                quick
                Spacer(minLength: 0)
                controls
            }
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { backdrop }
            .navigationTitle("وجهي")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("ودجت جديد", systemImage: "plus.square.on.square") { sheet = .maker } }
                ToolbarItem(placement: .topBarLeading) { Button("قل له", systemImage: "sparkles") { panel = true }.symbolEffect(.bounce, value: panel) }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("المزيد", systemImage: "ellipsis") {
                        Button("يتابع معي", systemImage: "sofa.fill") { watching = true }
                        Button("شخصياتي", systemImage: "person.2.crop.square.stack") { sheet = .faces }
                        Button("سيلفي لاثنين", systemImage: "camera.fill") { sheet = .selfie }
                        Button("صورة افتار", systemImage: "person.crop.square") { sheet = .avatar }
                        Button("بانر وهيدر", systemImage: "rectangle.on.rectangle.angled") { sheet = .banner }
                        Button("مجسم للكمبيوتر", systemImage: "rotate.3d") { sheet = .model }
                        Button("الودجت", systemImage: "square.grid.2x2") { sheet = .widgets }
                        Toggle("توفير الطاقة", systemImage: "leaf", isOn: $model.saving)
                        Divider()
                        Button("جيب وجهي من بطاقتي", systemImage: "person.crop.circle") { model.fromCard() }
                        if model.source == .stopped { Button("جرب مرة ثانية", systemImage: "arrow.clockwise") { model.retry() } }
                        Button("التقرير", systemImage: "doc.text") { sheet = .report }
                    }
                }
            }
            .sheet(item: $sheet) { which in
                switch which {
                case .moves: MovesView()
                case .widgets: WidgetsView()
                case .report: ReportView()
                case .maker: MakerView(custom: Custom())
                case .faces: OwnFacesView()
                case .avatar: AvatarView()
                case .banner: BannerView()
                case .selfie: SelfieView()
                case .model: ModelView()
                case .stickers: StickersView()
                case .wallpaper: WallpaperView()
                case .mood: MoodPage()
                case .study: StudyView()
                case .group: GroupPhotoView()
                case .film: MonthFilmView()
                case .talk: TalkView()
                case .outfits: OutfitsView()
                }
            }
        }
        .animation(.snappy, value: model.source)
        .fullScreenCover(isPresented: $watching) { WatchView() }
        .overlay { if panel { SayPanel(pick: run, close: { panel = false }) } }
        .onReceive(NotificationCenter.default.publisher(for: .init("alike.action"))) { note in
            switch (note.object as? String).flatMap(AlikeAction.init(rawValue:)) {
            case .panel: panel = true
            case .study: sheet = .study
            case .watch: watching = true
            case .stickers: sheet = .stickers
            case nil: break
            }
        }
        .task {
            if CommandLine.arguments.contains("-panel") { try? await Task.sleep(for: .seconds(4)); panel = true }
            if CommandLine.arguments.contains("-watch") { try? await Task.sleep(for: .seconds(4)); watching = true }
            #if DEBUG
            if CommandLine.arguments.contains("-newface") {      // the same way a tap on the button goes
                sheet = .faces; try? await Task.sleep(for: .seconds(6)); model.openEditor(.new)
            }
            if CommandLine.arguments.contains("-rename") {
                sheet = .faces; try? await Task.sleep(for: .seconds(6)); if let last = model.faces.last { model.askName(last.id) }
            }
            #endif
            if CommandLine.arguments.contains("-widgets") { sheet = .widgets }
            if CommandLine.arguments.contains("-maker") { sheet = .maker }
            if CommandLine.arguments.contains("-faces") { sheet = .faces }
            if CommandLine.arguments.contains("-avatar") { sheet = .avatar }
            if CommandLine.arguments.contains("-banner") { sheet = .banner }
            if CommandLine.arguments.contains("-selfie") { try? await Task.sleep(for: .seconds(3)); sheet = .selfie }
            if CommandLine.arguments.contains("-model") { sheet = .model }
            if CommandLine.arguments.contains("-moves") { try? await Task.sleep(for: .seconds(4)); sheet = .moves }
        }
    }

    /// What each button in the panel opens.
    private func run(_ one: SayPanel.Action) {
        switch one {
        case .outfit: sheet = .outfits
        case .wallpaper: sheet = .wallpaper
        case .morningSticker: sheet = .stickers
        case .mood: sheet = .mood
        case .study: sheet = .study
        case .group: sheet = .group
        case .dayFilm: sheet = .film
        case .voice: sheet = .talk
        case .watch, .remind: watching = true
        case .surprise: if let any = model.reactions.randomElement() { model.react(any) }
        case .sleep: if let name = model.reactions.first(where: { $0.contains("sleep") || $0.contains("yawn") }) { model.react(name) }
        }
    }

    private var stage: some View {
        Group {
            if !model.works {
                Image(systemName: "face.dashed").font(.system(size: 120, weight: .thin)).foregroundStyle(.secondary)
            } else if Engine.shared.ready {
                MemojiStage()
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .frame(maxHeight: 380)
        .contentShape(.rect)
        .onTapGesture { if let any = model.reactions.randomElement() { model.react(any) } }
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in Engine.shared.stir() })
        .accessibilityLabel("ميموجيك")
        .accessibilityAddTraits(.isButton)
    }

    /// Five reactions one tap away, then all of them.
    private var quick: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                ForEach(Quick.all) { one in
                    if let name = one.name(in: model.reactions) {
                        Button { model.react(name) } label: { Image(systemName: one.symbol).frame(width: 30, height: 34) }
                            .accessibilityLabel(one.title)
                    }
                }
                Button { sheet = .moves } label: { Image(systemName: "square.grid.2x2").frame(width: 30, height: 34) }
                    .accessibilityLabel("كل الحركات")
            }
            .font(.title3)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
        }
        .disabled(!model.works)
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                Button { model.openEditor() } label: {
                    Label(model.source == .sample ? "سو وجهي" : "عدل وجهي", systemImage: "pencil").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                Button { model.toggleFollow() } label: {
                    Label(model.following ? "وقف" : "قلدني", systemImage: model.following ? "stop.fill" : "faceid").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                if model.mine.count > 1 && model.source != .made {
                    Button("التالي", systemImage: "arrow.trianglehead.2.clockwise") { model.next() }.labelStyle(.iconOnly).buttonStyle(.glass)
                }
            }
            .font(.headline)
            .controlSize(.extraLarge)
        }
        .padding(.horizontal, 20)
        .disabled(!model.works)
    }

    private var backdrop: some View {
        LinearGradient(colors: [Color(light: 0x9FD2FF, dark: 0x0D2B52), Color(light: 0xF4FAFF, dark: 0x01040A)], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

/// The buttons under the face. Apple's names for its reactions can change, so each looks for the first one that is there.
struct Quick: Identifiable {
    var symbol: String
    var title: String
    var words: [String]
    var id: String { symbol }
    func name(in all: [String]) -> String? {
        for word in words { if let one = all.first(where: { $0.lowercased().contains(word) }) { return one } }
        return nil
    }
    static let all = [
        Quick(symbol: "heart.fill", title: "حب", words: ["heart", "love", "kiss"]),
        Quick(symbol: "sparkles", title: "مبهور", words: ["star", "mind", "party", "celebrat"]),
        Quick(symbol: "moon.stars.fill", title: "نعسان", words: ["sleep", "yawn", "tired"]),
        Quick(symbol: "hand.thumbsup.fill", title: "تمام", words: ["thumbsup", "thumbs", "ok"]),
        Quick(symbol: "flame.fill", title: "معصب", words: ["angry", "rage", "steam", "huff", "mad"]),
    ]
}

/// All of Apple's reactions, drawn with the owner's own face.
struct MovesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Model.self) private var model
    @Environment(Store.self) private var store

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(model.reactions, id: \.self) { name in
                        Button { model.react(name); dismiss() } label: { MoveCell(name: name, picked: store.life.look == name) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Engine.shared.title(forReaction: name))
                            .contextMenu {
                                if store.life.look == name {
                                    Button("رجع الودجت يتغير مع يومي", systemImage: "arrow.uturn.backward") { store.life.look = "" }
                                } else {
                                    Button("حطها في الودجت", systemImage: "square.grid.2x2") { pick(name) }
                                }
                            }
                    }
                }
                .padding(.horizontal, 16)
                Text("اضغط مطول على أي حركة عشان تحطها في الودجت").font(.footnote).foregroundStyle(.secondary).padding()
            }
            .navigationTitle("الحركات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق", systemImage: "xmark") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func pick(_ name: String) {
        Task {
            guard let data = await Faces.shared.move(name)?.pngData() else { return }
            Shared.save(data, as: "face-picked")
            store.life.look = name
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}

private struct MoveCell: View {
    var name: String
    var picked: Bool
    @State private var image: UIImage?

    var body: some View {
        RoundedRectangle(cornerRadius: 24).fill(Color.sky)
        .aspectRatio(1, contentMode: .fit)
        .overlay {
            if let image { Image(uiImage: image).resizable().scaledToFit().padding(10).transition(.opacity) } else { ProgressView() }
        }
        .overlay { if picked { RoundedRectangle(cornerRadius: 24).strokeBorder(Color.accentColor, lineWidth: 3) } }
        .animation(.snappy, value: image)
        .task { image = await Faces.shared.move(name) }
    }
}

/// What each widget looks like with the owner's own things in it, and how to add one.
struct WidgetsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Store.self) private var store

    var body: some View {
        let entry = Snapshot(date: .now, life: store.life)
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    MineRow()
                    NextCard(entry: entry).padding(16).frame(height: 160).background(Color.hero).clipShape(.rect(cornerRadius: 26))
                    HStack(spacing: 18) {
                        FaceCard(entry: entry).padding(16).frame(height: 160).frame(maxWidth: .infinity).background(Color.sky, in: .rect(cornerRadius: 26))
                        SleepCard(entry: entry).padding(16).frame(height: 160).frame(maxWidth: .infinity).background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26))
                    }
                    MoodCard(entry: entry).padding(16).frame(height: 160).background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26))
                    VStack(alignment: .leading, spacing: 14) {
                        Label("اضغط مطول على الشاشة الرئيسية", systemImage: "hand.tap")
                        Label("تعديل، ثم إضافة ودجت", systemImage: "plus")
                        Label("ابحث عن Alike واختر الشكل", systemImage: "magnifyingglass")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26))
                }
                .id(Faces.shared.version)
                .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("الودجت")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق", systemImage: "xmark") { dismiss() } } }
        }
    }
}

/// What worked and what did not, for sending back. Holds counts and names of calls, no Memoji data.
struct ReportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Store.self) private var store
    @State private var file: URL?
    private let text = "shared \(Shared.route), widgets read it: \(Shared.load("widget-read") != nil)\n" + Engine.shared.report

    var body: some View {
        NavigationStack {
            ScrollView {
                if let file { ShareLink(item: file) { Label("أرسل ملف الودجت", systemImage: "square.and.arrow.up") }.buttonStyle(.borderedProminent).padding(.top) }
                Text(text)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .task { file = store.forWidgets() }
            .environment(\.layoutDirection, .leftToRight)
            .navigationTitle("التقرير")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("تم", systemImage: "checkmark") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { ShareLink(item: text) }
            }
        }
    }
}

import SwiftUI

@main
struct LiveMemojiApp: App {
    init() { logCrashes(); Answers.shared.listen() }

    var body: some Scene {
        WindowGroup {
            Group {
                if CommandLine.arguments.contains("-try") { TryView().ignoresSafeArea() }
                else if CommandLine.arguments.contains("-introsheet") { IntroSheet() }
                else if CommandLine.arguments.contains("-introonly") { Text("Alike").font(.largeTitle).modifier(Intro()) }
                else { Pages().modifier(Intro()) }
            }
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
        }
    }
}

enum Page: Hashable { case face, photos, characters, day, friends }

struct Pages: View {
    @Environment(\.scenePhase) private var phase
    @State private var model = Model()
    @State private var store = Store()
    @State private var page = Page.face

    var body: some View {
        TabView(selection: $page) {
            Tab("وجهي", systemImage: "face.smiling.inverse", value: Page.face) { FacePage() }
            Tab("صوري", systemImage: "paintbrush.pointed.fill", value: Page.photos) { PhotosPage() }
            Tab("شخصياتي", systemImage: "person.2.crop.square.stack.fill", value: Page.characters) { OwnFacesView(inTab: true) }
            Tab("يومي", systemImage: "calendar", value: Page.day) { DayPage() }
            Tab("شلتي", systemImage: "person.3.fill", value: Page.friends) { FriendsPage() }
        }
        .environment(model)
        .environment(store)
        .onOpenURL { store.open($0) }
        .onChange(of: page) { model.awake(page == .face) }
        .onChange(of: phase) {
            if phase == .active { store.reread(); pending(); dressForNow(); IslandControl.endFinished(); IslandDay.keep(store.life) }
            model.awake(phase == .active && page == .face)
        }
        .onReceive(NotificationCenter.default.publisher(for: .init("mood"))) { _ in store.reread() }
        .onChange(of: store.life) { IslandDay.keep(store.life) }
        .alert(store.arrived?.week == nil ? "وجه جديد للشلة" : "جدول جديد", isPresented: .init(get: { store.arrived != nil }, set: { if !$0 { store.arrived = nil } }), presenting: store.arrived) { parcel in
            Button(parcel.week == nil ? "أضفه" : "ركبه") {
                store.accept(parcel)
                page = parcel.week == nil ? .friends : .day
            }
            Button("إلغاء", role: .cancel) {}
        } message: { parcel in
            Text(parcel.week == nil ? "أضيف \(parcel.name ?? "صديق") لشلتك؟" : store.life.week.isEmpty ? "أحطه في صفحة يومي والودجت؟" : "بيحل محل جدولك الحالي واختباراته")
        }
        .alert("ما قدرت أفتح الملف", isPresented: $store.badFile) { Button("تم") {} } message: { Text("لازم يكون ملف من Alike") }
        .task {
            demo()
            model.start()
            pending()
            await arguments()
            try? await Task.sleep(for: .seconds(8)); dressForNow(); model.makeClaude(); IslandDay.keep(store.life)
        }
    }

    /// The smart wardrobe: the outfit that goes with this time of day.
    private func dressForNow() {
        guard let outfit = Wardrobe.now(), model.wearing != outfit.name, !model.faces.isEmpty else { return }
        model.wear(outfit)
    }

    /// Something asked for by Siri, a shortcut or the Control Center, left as a note before the app opened.
    private func pending() {
        guard let raw = Shared.load("pending-action"), !raw.isEmpty, let what = AlikeAction(rawValue: String(decoding: raw, as: UTF8.self)) else { return }
        Shared.save(Data(), as: "pending-action")
        page = .face
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            NotificationCenter.default.post(name: .init("alike.action"), object: what.rawValue)
        }
    }

    /// Test starts, used by the simulator run.
    private func arguments() async {
        let said = CommandLine.arguments
        if let i = said.firstIndex(of: "-page"), i + 1 < said.count { page = [.face, .photos, .characters, .day, .friends][min(4, Int(said[i + 1]) ?? 0)] }
        if said.contains("-editor") { model.openEditor() }
        if said.contains("-react"), let first = model.reactions.first {
            try? await Task.sleep(for: .seconds(12))
            Engine.shared.react(first)
        }
    }

    /// A made-up week, so the pages and widgets can be looked at.
    private func demo() {
        guard CommandLine.arguments.contains("-demo") else { return }
        var life = Life()
        let subjects = ["العلوم", "الرياضيات", "التاريخ", "الفن", "الإنجليزي", "الرياضة"]
        for day in 1...7 { life.week.days["\(day)"] = subjects.indices.map { subjects[($0 + day) % subjects.count] } }
        let soon = Day.calendar.date(byAdding: .day, value: 1, to: .now)!
        life.exams = [Exam(subject: "التاريخ", note: "الفصل الثاني", day: Day.key(soon))]
        let today = Day.calendar.component(.day, from: .now)
        for back in 1..<max(today, 2) {
            if let day = Day.calendar.date(byAdding: .day, value: -back, to: .now), back % 6 != 0 { life.moods[Day.key(day)] = Mood(rawValue: [0, 1, 1, 2, 0, 3, 1][back % 7]) }
        }
        store.life = life
        // two made widgets: a colour with a chosen move, and a photo with words in a bubble
        var one = Custom(size: .small, colour: 0xFF9F0A, words: "صباح الفل")
        one.arrange()
        var two = Custom(size: .medium, photo: true, words: "اليوم يومك يا بطل", bubble: true)
        two.arrange()
        let scene = UIGraphicsImageRenderer(size: CGSize(width: 1100, height: 700)).image { c in
            let colours = [UIColor.systemTeal.cgColor, UIColor.systemIndigo.cgColor] as CFArray
            c.cgContext.drawLinearGradient(CGGradient(colorsSpace: nil, colors: colours, locations: [0, 1])!, start: .zero, end: CGPoint(x: 1100, y: 700), options: [])
            UIColor.systemYellow.setFill()
            c.cgContext.fillEllipse(in: CGRect(x: 120, y: 90, width: 220, height: 220))
        }
        if let raw = scene.filling(two.size.points, dots: 480_000).jpegData(compressionQuality: 0.8) { Shared.save(raw, as: two.photoFile) }
        store.customs = [one, two]
        store.keepCustoms()
        // a friend, by way of the real file: made, opened and accepted
        if CommandLine.arguments.contains("-friend") {
            Task {
                try? await Task.sleep(for: .seconds(2))
                store.life.name = "صديق تجربة"
                if let url = store.card() { store.open(url); if let parcel = store.arrived { store.accept(parcel); store.arrived = nil } }
                print("friend:", store.friends.map { "\($0.name) \($0.memoji?.count ?? 0) bytes" })
            }
        }
    }
}

/// The engine's own view, placed in SwiftUI. There is one view, so the page on top holds it,
/// and it goes back to the page underneath when that one closes.
struct MemojiStage: UIViewRepresentable {
    func makeUIView(context: Context) -> StageBox { StageBox() }
    func updateUIView(_ box: StageBox, context: Context) {}
}

final class StageBox: UIView {
    private static let boxes = NSHashTable<StageBox>.weakObjects()

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { Self.boxes.add(self); adopt(); return }
        Self.boxes.remove(self)
        if Engine.shared.view?.superview === self { Self.boxes.allObjects.last { $0.window != nil }?.adopt() }
    }

    func adopt() {
        guard let view = Engine.shared.view, view.superview !== self else { return }
        view.removeFromSuperview()
        view.frame = bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(view)
    }
}

/// A kept picture of the Memoji that changes when the Memoji does.
struct Face: View {
    var pose: Pose
    var body: some View { FaceImage(name: pose.file).id(Faces.shared.version) }
}

/// The engine tests, run in the simulator with `-try <number>`.
struct TryView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> TryController { TryController() }
    func updateUIViewController(_ controller: TryController, context: Context) {}
}

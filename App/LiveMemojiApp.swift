import SwiftUI

@main
struct LiveMemojiApp: App {
    init() { logCrashes() }

    var body: some Scene {
        WindowGroup {
            Group {
                if CommandLine.arguments.contains("-try") { TryView().ignoresSafeArea() }
                else if CommandLine.arguments.contains("-introsheet") { IntroSheet() }
                else if CommandLine.arguments.contains("-introonly") { Text("Alike").font(.largeTitle).modifier(Intro()) }
                else { HomeView().modifier(Intro()) }
            }
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
        }
    }
}

/// What the app knows about the Memoji on screen.
@MainActor @Observable
final class Model {
    enum Source { case looking, own, made, sample, broken, stopped }

    var source: Source = .looking
    var mine: [Data] = []
    var index = 0
    var following = false
    var reactions: [String] = []

    private let file = URL.documentsDirectory.appending(path: "memoji.data")
    private let engine = Engine.shared

    var line: String {
        switch source {
        case .looking: "أدور ميموجيك"
        case .own: "هذا ميموجيك من جوالك"
        case .made: "ميموجيك"
        case .sample: "هذا وجه تجربة، سو وجهك من الزر تحت"
        case .stopped: "وقف التطبيق وهو يرسم المرة اللي راحت. افتح التقرير من المزيد وأرسله"
        case .broken: "المحرك ما اشتغل على هذا النظام"
        }
    }

    /// Draws again after a stop, when asked to.
    func retry() { UserDefaults.standard.set(false, forKey: "drawing"); start() }

    func start() {
        if UserDefaults.standard.bool(forKey: "drawing") { source = .stopped; return }
        guard engine.load() else { source = .broken; return }
        reactions = engine.reactions
        if let saved = try? Data(contentsOf: file), engine.show(saved) {
            source = .made
            return
        }
        source = engine.show(nil) ? .looking : .broken
        engine.readOwn { found in
            Task { @MainActor in
                self.mine = found
                if let first = found.first, self.engine.show(first) { self.source = .own }
                else if self.source == .looking { self.source = .sample }
            }
        }
    }

    func next() {
        guard mine.count > 1 else { return }
        index = (index + 1) % mine.count
        if engine.show(mine[index]) { source = .own }
    }

    func fromCard() {
        engine.readFromMyCard { data in
            Task { @MainActor in if let data { self.keep(data) } }
        }
    }

    func openEditor() {
        let current = try? Data(contentsOf: file)
        guard let editor = engine.editor(for: current, done: { data in
            Task { @MainActor in if let data { self.keep(data) } }
        }) else { return }
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        top?.present(editor, animated: true)
    }

    func toggleFollow() {
        following.toggle()
        engine.followFace(following)
    }

    private func keep(_ data: Data) {
        guard engine.show(data) else { return }
        try? data.write(to: file, options: .atomic)
        source = .made
    }
}

/// The engine's own view, placed in SwiftUI.
struct MemojiStage: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let box = UIView()
        guard let view = Engine.shared.view else { return box }
        view.frame = box.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        box.addSubview(view)
        return box
    }
    func updateUIView(_ box: UIView, context: Context) {}
}

/// The engine tests, run in the simulator with `-try <number>`.
struct TryView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> TryController { TryController() }
    func updateUIViewController(_ controller: TryController, context: Context) {}
}

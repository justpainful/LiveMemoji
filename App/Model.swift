import SwiftUI
import UserNotifications
import WidgetKit

/// One character: the owner, or anybody they made. It has its own name, and a small picture for the list.
struct OwnFace: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String?
    /// Set for an outfit: the character it belongs to. The character itself is the first outfit.
    var parent: UUID?
    var data: Data
    var root: UUID { parent ?? id }
    var picture: Data?
}

/// What the app knows about the Memoji on screen.
@MainActor @Observable
final class Model {
    enum Source { case looking, own, made, sample, broken, stopped }

    var source: Source = .looking
    var mine: [Data] = []
    /// Every character made here, and the one that is the owner's face in the app and the widgets.
    private(set) var faces: [OwnFace] = []
    private(set) var current: UUID?
    var index = 0
    var following = false
    /// What the editor is open for: the owner's face, another character, or one of those that are there.
    /// An outfit starts from the character as it is.
    enum Edit { case mine, new, one(UUID), look(of: UUID) }
    private var editing = false
    var reactions: [String] = []
    var saving = UserDefaults.standard.bool(forKey: "saving") {
        didSet { UserDefaults.standard.set(saving, forKey: "saving"); engine.saving = saving }
    }

    private let file = URL.documentsDirectory.appending(path: "memoji.data")
    private let shelf = URL.documentsDirectory.appending(path: "memojis.json")
    private let engine = Engine.shared

    var works: Bool { source != .broken && source != .stopped }
    var problem: String? {
        switch source {
        case .looking: "أدور ميموجيك"
        case .sample: "هذا وجه تجربة، سو وجهك من الزر تحت"
        case .stopped: "وقف التطبيق وهو يرسم. جرب مرة ثانية من المزيد"
        case .broken: "المحرك ما اشتغل على هذا النظام"
        case .own, .made: nil
        }
    }

    /// Draws again after a stop, when asked to.
    func retry() { UserDefaults.standard.set(false, forKey: "drawing"); start() }

    func start() {
        if UserDefaults.standard.bool(forKey: "drawing") { source = .stopped; return }
        engine.saving = saving
        guard engine.load() else { source = .broken; return }
        reactions = engine.reactions
        #if DEBUG
        defer { if CommandLine.arguments.contains("-two"), let one = engine.recipe { faces = [OwnFace(data: one), OwnFace(data: one + Data([0]))]; current = faces[0].id; faces[1].name = "نجم"; faces += [OwnFace(name: "شتوي", parent: faces[0].id, data: one + Data([0, 0])), OwnFace(name: "رسمي", parent: faces[0].id, data: one + Data([0, 0, 0]))]; picture(); drawMissing() } }
        #endif
        faces = (try? JSONDecoder().decode([OwnFace].self, from: Data(contentsOf: shelf))) ?? []
        Faces.shared.finished = { [weak self] in self?.picture() }
        if let saved = try? Data(contentsOf: file), engine.show(saved) {
            let told = UserDefaults.standard.string(forKey: "face.current").flatMap(UUID.init(uuidString:))      // copies look the same
            if let known = faces.first(where: { $0.id == told && $0.data == saved }) ?? faces.first(where: { $0.data == saved }) { current = known.id } else { add(saved) }
            source = .made
            Faces.shared.refresh(for: saved)
            drawMissing()
            return
        }
        source = engine.show(nil) ? .looking : .broken
        engine.readOwn { found in
            Task { @MainActor in
                self.mine = found
                if let first = found.first, self.engine.show(first) { self.source = .own; Faces.shared.refresh(for: first) }
                else if self.source == .looking { self.source = .sample; Faces.shared.refresh(for: nil) }
            }
        }
    }

    func next() {
        guard mine.count > 1 else { return }
        index = (index + 1) % mine.count
        if engine.show(mine[index]) { source = .own; Faces.shared.refresh(for: mine[index]) }
    }

    func fromCard() {
        engine.readFromMyCard { data in
            Task { @MainActor in if let data { self.keep(data, new: true) } }
        }
    }

    /// Apple's editor, on top of whatever is open.
    func openEditor(_ what: Edit = .mine) {
        Task {
            await Self.settled()
            show(editorFor: what)
        }
    }

    /// A page on its way out takes everything on top of it along, so wait until it is gone.
    private static func settled() async { for _ in 0..<60 where closing { try? await Task.sleep(for: .milliseconds(50)) } }

    private static var root: UIViewController? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.keyWindow?.rootViewController
    }

    private static var closing: Bool {
        var one = root?.presentedViewController
        while let now = one { if now.isBeingDismissed || now.isBeingPresented { return true }; one = now.presentedViewController }
        return false
    }

    private static var top: UIViewController? {
        var top = root
        while let next = top?.presentedViewController { top = next }
        return top
    }

    private func show(editorFor what: Edit) {
        editing = true
        let now: Data? = switch what {
        case .mine: try? Data(contentsOf: file)
        case .new: nil
        case .one(let id), .look(let id): faces.first { $0.id == id }?.data
        }
        guard let editor = engine.editor(for: now, done: { data in
            Task { @MainActor in self.editing = false; if let data { self.made(data, what) } }
        }) else { failed(what); return }
        Self.top?.present(editor, animated: true)
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            let there = editor.viewIfLoaded?.window != nil
            engine.note("editor on screen: \(there)")
            if !there && editing { failed(what) }
        }
    }

    private func failed(_ what: Edit) {
        editing = false
        let ask = UIAlertController(title: "محرر الميموجي ما فتح", message: "التقرير تلقاه في المزيد", preferredStyle: .alert)
        ask.addAction(UIAlertAction(title: "جرب مرة ثانية", style: .default) { _ in self.openEditor(what) })
        ask.addAction(UIAlertAction(title: "إغلاق", style: .cancel))
        Self.top?.present(ask, animated: true)
    }

    /// A new character stands by itself: the owner's face stays the way it is.
    private func made(_ data: Data, _ what: Edit) {
        switch what {
        case .mine: keep(data)
        case .one(let id) where id == current: keep(data)
        case .one(let id):
            guard let i = faces.firstIndex(where: { $0.id == id }), engine.accepts(data) else { return }
            faces[i].data = data; faces[i].picture = nil
            store(); drawMissing()
        case .new:
            if faces.isEmpty { keep(data, new: true); return }
            guard engine.accepts(data) else { return }
            append(OwnFace(data: data))
        case .look(let id):
            guard let from = faces.first(where: { $0.id == id }), engine.accepts(data) else { return }
            append(OwnFace(parent: from.root, data: data))
        }
    }

    private func append(_ one: OwnFace) {
        faces.append(one)
        store(); drawMissing()
        askName(one.id)
    }

    /// Puts on a ready outfit: an outfit of the owner's character with these clothes, made once and then worn again.
    @discardableResult func wear(_ outfit: Outfit) -> Bool {
        guard let me = faces.first(where: { $0.id == current }), let base = faces.first(where: { $0.id == me.root }) else { return false }
        if let made = faces.first(where: { $0.root == me.root && $0.name == outfit.name }) { use(made); return true }
        guard let data = engine.dress(base.data, parts: outfit.parts, colours: outfit.colours), engine.accepts(data) else { return false }
        let one = OwnFace(name: outfit.name, parent: me.root, data: data)
        faces.append(one)
        store()
        use(one)
        return true
    }

    /// Claude's own character, made once from Apple's plain Memoji: copper hair, round gold glasses, an orange cardigan.
    func makeClaude() {
        guard !faces.isEmpty, !faces.contains(where: { $0.name == "كلاود" }),
              let data = engine.dress(Data(), parts: [1: "wavy_short_up_bedHead", 4: "none", 5: "round", 34: "cardigan"],
                                      colours: [1: ["Auburn"], 5: ["Gold"], 34: ["Orange", "White"]]),
              engine.accepts(data) else { return }
        faces.append(OwnFace(name: "كلاود", data: data))
        store()
        drawMissing()
    }
    var claude: OwnFace? { faces.first { $0.name == "كلاود" && $0.parent == nil } }

    /// The name of the outfit worn now, when it is one of the ready ones.
    var wearing: String? { faces.first { $0.id == current }?.name }

    /// Another character that starts the same and goes its own way.
    func copy(_ one: OwnFace) { append(OwnFace(name: "نسخة من \(title(one))", data: one.data, picture: one.picture)) }

    /// The characters without their outfits, the owner's own first.
    var characters: [OwnFace] {
        let mine = root(current)
        return faces.filter { $0.parent == nil && $0.id == mine } + faces.filter { $0.parent == nil && $0.id != mine }
    }
    func looks(of root: UUID) -> [OwnFace] { faces.filter { $0.id == root } + faces.filter { $0.parent == root } }
    private func root(_ id: UUID?) -> UUID? { faces.first { $0.id == id }?.root }
    /// Whether the owner's face is this character, in any outfit.
    func isMine(_ one: OwnFace) -> Bool { one.root == root(current) }

    func title(_ one: OwnFace) -> String {
        guard let whole = faces.first(where: { $0.id == one.root }) else { return "" }
        if let name = whole.name, !name.isEmpty { return name }
        return isMine(one) ? "أنا" : "شخصية \((faces.filter { $0.parent == nil }.firstIndex { $0.id == whole.id } ?? 0) + 1)"
    }
    func lookTitle(_ one: OwnFace) -> String {
        guard let parent = one.parent else { return "الأساسية" }
        if let name = one.name, !name.isEmpty { return name }
        return "إطلالة \((looks(of: parent).firstIndex { $0.id == one.id } ?? 0) + 1)"
    }

    func askName(_ id: UUID) {
        Task {
            await Self.settled()
            let outfit = faces.first { $0.id == id }?.parent != nil
            let ask = UIAlertController(title: outfit ? "وش اسم الإطلالة؟" : "وش اسم الشخصية؟", message: nil, preferredStyle: .alert)
            ask.addTextField { field in
                field.placeholder = outfit ? "شتوي، صيفي، رسمي" : "الاسم"
                field.text = self.faces.first { $0.id == id }?.name
                field.clearButtonMode = .whileEditing
            }
            ask.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
            ask.addAction(UIAlertAction(title: "تم", style: .default) { [weak ask] _ in
                guard let i = self.faces.firstIndex(where: { $0.id == id }) else { return }
                let typed = (ask?.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                self.faces[i].name = typed.isEmpty ? nil : typed
                self.store()
            })
            Self.top?.present(ask, animated: true)
        }
    }

    /// The pictures of the characters that are not in use. The one in use is drawn with the other faces.
    private func drawMissing() {
        let name = Pose.happy.moves.first(where: reactions.contains) ?? reactions.first ?? ""
        for one in faces where one.picture == nil && one.id != current {
            Task {
                guard let picture = await Faces.shared.move(name, of: one.data)?.pngData(),
                      let i = faces.firstIndex(where: { $0.id == one.id && $0.data == one.data }) else { return }
                faces[i].picture = picture
                store()
            }
        }
    }

    func toggleFollow() {
        following.toggle()
        engine.followFace(following)
    }

    /// The other pages and the background draw nothing.
    func awake(_ on: Bool) {
        engine.setAwake(on)
        if !on { following = false }
    }

    func react(_ name: String) { if following { toggleFollow() }; engine.react(name) }

    private func keep(_ data: Data, new: Bool = false) {
        guard engine.show(data) else { return }
        if !new, let i = faces.firstIndex(where: { $0.id == current }) { faces[i].data = data; faces[i].picture = nil }
        else if let same = faces.first(where: { $0.data == data }) { current = same.id }
        else { add(data) }
        inUse(data)
    }

    func use(_ one: OwnFace) {
        guard one.id != current, engine.show(one.data) else { return }
        current = one.id
        inUse(one.data)
    }

    /// A character goes with all its outfits. The one that is the owner's face stays.
    func remove(_ one: OwnFace) {
        guard one.parent == nil ? !isMine(one) : one.id != current else { return }
        faces.removeAll { $0.id == one.id || $0.parent == one.id }
        store()
    }

    private func add(_ data: Data) { let one = OwnFace(data: data); faces.append(one); current = one.id; store() }

    private func inUse(_ data: Data) {
        try? data.write(to: file, options: .atomic)
        source = .made
        store()
        Faces.shared.refresh(for: data)
    }

    private func store() { UserDefaults.standard.set(current?.uuidString, forKey: "face.current"); if let raw = try? JSONEncoder().encode(faces) { try? raw.write(to: shelf, options: .atomic) } }

    /// The faces were just drawn: keeps one for the list.
    private func picture() {
        guard let i = faces.firstIndex(where: { $0.id == current }), let now = Shared.load(Pose.happy.file), faces[i].picture != now else { return }
        faces[i].picture = now
        store()
    }
}

/// Pictures of the Memoji, made once for each face and kept for the widgets and the pages.
@MainActor @Observable
final class Faces {
    static let shared = Faces()
    private(set) var version = 0
    private(set) var busy = false
    /// Told when the pictures belong to the Memoji in use.
    var finished: (() -> Void)?
    private var moves: [String: UIImage] = [:]
    private var others: [String: UIImage] = [:]
    private var work: Task<Void, Never>?
    private var tail: Task<UIImage?, Never>?
    private var mark = ""

    private static let folder: URL = {
        let url = URL.cachesDirectory.appending(path: "moves")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    private static func mark(of memoji: Data?) -> String {
        let sum = (memoji ?? Data()).reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1) }
        return "2-\(memoji?.count ?? 0)-\(sum)"
    }

    /// Draws the plain faces again only when the Memoji changed.
    func refresh(for memoji: Data?) {
        let new = Self.mark(of: memoji)
        if new != mark { moves = [:] }
        mark = new
        let told = Shared.load("face-mark").map { String(decoding: $0, as: UTF8.self) }
        guard told != new || Shared.load(Pose.calm.file) == nil else { work?.cancel(); finished?(); return }
        work?.cancel()
        work = Task {
            busy = true
            defer { busy = false }
            try? await Task.sleep(for: .seconds(3.5))                                   // after the opening, and after the live face has settled
            var made = 0
            for pose in Pose.allCases {
                if Task.isCancelled { return }
                let known = Engine.shared.reactions
                let name = pose.moves.first(where: known.contains) ?? known.first ?? ""
                if let data = await draw(name, as: pose)?.pngData() { Shared.save(data, as: pose.file); made += 1 }
                version += 1
                try? await Task.sleep(for: .milliseconds(120))
            }
            if Task.isCancelled { return }
            if let look = Life.read()?.look, !look.isEmpty, let data = await draw(look)?.pngData() { Shared.save(data, as: "face-picked") }
            if made > 0 { Shared.save(Data(new.utf8), as: "face-mark") }
            version += 1
            finished?()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// A picture of one of Apple's own reactions, for the picker.
    func move(_ name: String) async -> UIImage? {
        if let one = moves[name] { return one }
        let file = Self.folder.appending(path: "\(mark)-\(name).png")
        if let one = UIImage(contentsOfFile: file.path) { moves[name] = one; return one }
        guard let one = await draw(name) else { return nil }
        moves[name] = one
        try? one.pngData()?.write(to: file)
        return one
    }

    /// The same reaction at full quality, for a picture to keep. Not stored.
    func big(_ name: String, side: Double = 2048) async -> UIImage? { await draw(name, side: side) }

    /// The same two for a Memoji that may not be the one in use: another of the owner's, or a friend's.
    func move(_ name: String, of memoji: Data?) async -> UIImage? {
        let whose = Self.mark(of: memoji)
        if whose == mark { return await move(name) }
        let key = "\(whose)-\(name)"
        if let one = others[key] { return one }
        let file = Self.folder.appending(path: key + ".png")
        if let one = UIImage(contentsOfFile: file.path) { others[key] = one; return one }
        guard let one = await draw(name, whose: .some(memoji)) else { return nil }
        others[key] = one
        try? one.pngData()?.write(to: file)
        return one
    }
    func big(_ name: String, of memoji: Data?, side: Double = 2048) async -> UIImage? {
        Self.mark(of: memoji) == mark ? await draw(name, side: side) : await draw(name, side: side, whose: .some(memoji))
    }

    /// One at a time: each is a full drawing of the face. `whose` is left out for the one in use.
    private func draw(_ name: String, as pose: Pose? = nil, side: Double = 480, whose: Data?? = .none) async -> UIImage? {
        let before = tail
        let mine = Task { () -> UIImage? in
            _ = await before?.value
            if Task.isCancelled { return nil }
            #if targetEnvironment(simulator)
            if let stand = Self.standIn(pose?.rawValue ?? name, side, other: whose != nil) { return stand }
            #endif
            return await withCheckedContinuation { go in
                if case .some(let memoji) = whose { Engine.shared.still(name, of: memoji, side: side) { go.resume(returning: $0) } }
                else { Engine.shared.still(name, side: side) { go.resume(returning: $0) } }
            }
        }
        tail = mine
        return await mine.value
    }

    #if targetEnvironment(simulator)
    /// The simulator draws only the eyes, so the pages are looked at with an emoji in place of the face.
    private static func standIn(_ name: String, _ side: Double, other: Bool = false) -> UIImage? {
        guard CommandLine.arguments.contains("-standin") else { return nil }
        let known: [String: UInt32] = ["calm": 0x1F642, "happy": 0x1F604, "tired": 0x1F62A, "angry": 0x1F620, "sleepy": 0x1F634, "wink": 0x1F609, "focus": 0x1F9D0, "wow": 0x1F62E]
        let text = String(UnicodeScalar(other ? 0x1F920 : known[name] ?? 0x1F60E)!) as NSString
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            if CommandLine.arguments.contains("-chest"), name.count % 2 == 0 {
                (other ? UIColor(red: 0.62, green: 0.30, blue: 0.28, alpha: 1) : UIColor(red: 0.27, green: 0.35, blue: 0.43, alpha: 1)).setFill()
                UIBezierPath(roundedRect: CGRect(x: side * 0.16, y: side * 0.62, width: side * 0.68, height: side * 0.6), cornerRadius: side * 0.2).fill()
                text.draw(at: CGPoint(x: side * 0.16, y: -side * 0.03), withAttributes: [.font: UIFont.systemFont(ofSize: side * 0.6)])
                return
            }
            text.draw(at: CGPoint(x: side / 120, y: -side * 0.058), withAttributes: [.font: UIFont.systemFont(ofSize: side * 0.875)])
        }
    }
    #endif
}

// MARK: The owner's own things

struct Friend: Codable, Identifiable {
    var id = UUID()
    var name: String
    var picture: Data
    var memoji: Data?
    var mood: Mood?
    var day: String
}

/// What an .alike file can hold: somebody's face, or a timetable.
struct Parcel: Codable {
    var name: String?
    var picture: Data?
    /// The recipe of the Memoji, so it lives on the other phone too.
    var memoji: Data?
    var mood: Mood?
    var week: Week?
    var exams: [Exam]?
    var bed: Int?
    var faces: [String: Data]?
}

@MainActor @Observable
final class Store {
    var life: Life { didSet { if life != oldValue { save() } } }
    var friends: [Friend] { didSet { if let raw = try? JSONEncoder().encode(friends) { try? raw.write(to: Self.friendsFile, options: .atomic) } } }
    var customs = Custom.all()
    var arrived: Parcel?
    var badFile = false

    private static var friendsFile: URL { URL.documentsDirectory.appending(path: "friends.json") }

    init() {
        life = Life.read() ?? Life()
        friends = (try? JSONDecoder().decode([Friend].self, from: Data(contentsOf: Self.friendsFile))) ?? []
    }

    /// The mood may have been set from a widget or a notification meanwhile.
    func reread() { if let now = Life.read(), now != life { life = now } }

    private func save() {
        life.write()
        WidgetCenter.shared.reloadAllTimelines()
        Reminders.plan(life)
    }

    func keepCustoms() {
        if let raw = try? JSONEncoder().encode(customs) { Shared.save(raw, as: "customs.json") }
        WidgetCenter.shared.reloadAllTimelines()
    }

    func drop(_ custom: Custom) {
        customs.removeAll { $0.id == custom.id }
        Shared.drop(custom.photoFile)
        Shared.drop(custom.faceFile)
        try? FileManager.default.removeItem(at: MakerView.whole(custom))
        keepCustoms()
    }

    func set(_ mood: Mood?, on date: Date = .now) { life.moods[Day.key(date)] = mood }

    func open(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let raw = try? Data(contentsOf: url), raw.count < 5_000_000, let parcel = try? JSONDecoder().decode(Parcel.self, from: raw),
              parcel.week != nil || parcel.picture.flatMap(UIImage.init(data:)) != nil else { badFile = true; return }
        arrived = parcel
    }

    func accept(_ parcel: Parcel) {
        if let week = parcel.week {
            var next = life
            next.week = week
            if let exams = parcel.exams { next.exams = exams }
            if let bed = parcel.bed { next.bed = bed }
            life = next
        } else if let picture = parcel.picture {
            let name = parcel.name ?? "صديق"
            let friend = Friend(name: name, picture: picture, memoji: parcel.memoji.flatMap { Engine.shared.accepts($0) ? $0 : nil }, mood: parcel.mood, day: Day.key(.now))
            if let i = friends.firstIndex(where: { $0.name == name }) { friends[i] = friend } else { friends.append(friend) }
        }
    }

    /// Everything the widgets need, for putting it in the app file by hand when this copy may not share it.
    func forWidgets() -> URL? {
        var all: [String: Data] = [:]
        for name in Pose.allCases.map(\.file) + ["face-picked", "life.json"] { all[name] = Shared.load(name) }
        let url = URL.temporaryDirectory.appending(path: "ودجت.alike")
        guard all["face-calm"] != nil, let raw = try? JSONEncoder().encode(Parcel(faces: all)), (try? raw.write(to: url, options: .atomic)) != nil else { return nil }
        return url
    }

    /// The file sent to a friend: the Memoji and a picture of it, the name and today's mood. Nothing else leaves the phone.
    func card() -> URL? {
        let mood = life.moods[Day.key(.now)]
        guard let picture = Shared.load((mood?.pose ?? .happy).file) ?? Shared.load(Pose.calm.file) else { return nil }
        let parcel = Parcel(name: life.name.isEmpty ? nil : life.name, picture: picture, memoji: Engine.shared.recipe, mood: mood)
        let url = URL.temporaryDirectory.appending(path: (life.name.isEmpty ? "وجهي" : life.name.replacingOccurrences(of: "/", with: " ")) + ".alike")
        guard let raw = try? JSONEncoder().encode(parcel), (try? raw.write(to: url, options: .atomic)) != nil else { return nil }
        return url
    }
}

// MARK: Reminders

enum Reminders {
    /// Every night's mood question, and the evening before each exam.
    static func plan(_ life: Life) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in                  // the study and episode ones ("own.") stay
            center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter { !$0.hasPrefix("own.") })
            add(life, to: center)
        }
    }

    private static func add(_ life: Life, to center: UNUserNotificationCenter) {
        guard life.nightly else { return }
        let ask = UNMutableNotificationContent()
        ask.title = "كيف مزاجك اليوم؟"
        ask.body = "اضغط مطول واختر"
        ask.categoryIdentifier = "mood"
        ask.sound = .default
        if let url = picture() { ask.attachments = [url] }
        center.add(UNNotificationRequest(identifier: "mood", content: ask, trigger: UNCalendarNotificationTrigger(
            dateMatching: DateComponents(hour: life.nightlyAt / 60, minute: life.nightlyAt % 60), repeats: true)))
        for exam in life.exams.filter({ $0.day > Day.key(.now) }).sorted(by: { $0.day < $1.day }).prefix(20) {
            guard let eve = Day.calendar.date(byAdding: .day, value: -1, to: Day.date(exam.day)) else { continue }
            var when = Day.calendar.dateComponents([.year, .month, .day], from: eve)
            when.hour = 18
            let note = UNMutableNotificationContent()
            note.title = "بكرا اختبار \(exam.subject)"
            note.body = exam.note.isEmpty ? "راجع بدري ونم بدري" : exam.note
            note.sound = .default
            center.add(UNNotificationRequest(identifier: exam.id.uuidString, content: note, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }

    static func allow() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    private static func picture() -> UNNotificationAttachment? {
        guard let data = Shared.load(Pose.wink.file) else { return nil }
        let url = URL.temporaryDirectory.appending(path: "ask-\(UUID().uuidString).png")        // iOS moves the file away, so a new one each time
        guard (try? data.write(to: url)) != nil else { return nil }
        return try? UNNotificationAttachment(identifier: "face", url: url)
    }
}

/// Answers to the nightly question come here, also when the app is closed.
final class Answers: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Answers()
    func listen() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.setNotificationCategories([UNNotificationCategory(identifier: "mood", actions: Mood.allCases.map {
            UNNotificationAction(identifier: "\($0.rawValue)", title: $0.name)
        }, intentIdentifiers: [])])
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let mood = Int(response.actionIdentifier).flatMap(Mood.init(rawValue:)) else { return }
        var life = Life.read() ?? Life()
        life.moods[Day.key(response.notification.date)] = mood
        life.write()
        WidgetCenter.shared.reloadAllTimelines()
        await MainActor.run { NotificationCenter.default.post(name: .init("mood"), object: nil) }
    }
}

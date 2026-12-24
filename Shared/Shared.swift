import AppIntents
import SwiftUI
import UIKit
import WidgetKit

/// The place the app and its widgets both reach. Sideloading tools rename app groups, or drop them, so the names
/// are read from what this copy was really signed with. The keychain stands in when there is no group.
enum Shared {
    static let folder: URL? = {
        for name in groups { if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: name) { return url } }
        return nil
    }()
    /// A free account signs with "TEAM.*". The keychain takes that name as it is written, not as a pattern, so it is tried first.
    static let keys: [String] = {
        let raw = (entitlement("keychain-access-groups") as? [String]) ?? []
        return raw + raw.filter { $0.contains("*") }.map { $0.replacingOccurrences(of: "*", with: "alike") }
    }()
    /// This program's own copy, so the app never depends on the shared place for its own pages.
    private static let own: URL = {
        let url = URL.applicationSupportDirectory.appending(path: "shared")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    /// "g0 k2 *:0 alike:-34018 6": no group, two keychain groups with the answer each gave, and how many faces can be read.
    /// Shown small on a widget that has nothing to show, so a picture of it says why.
    static let route: String = {
        let tried = keys.map { group -> String in
            let item: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "alike", kSecAttrAccount: "try", kSecAttrAccessGroup: group]
            SecItemDelete(item as CFDictionary)
            let answer = SecItemAdd(item.merging([kSecValueData: Data([1]), kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock]) { $1 } as CFDictionary, nil)
            return "\(group.split(separator: ".").last ?? "-"):\(answer)"
        }
        return (["g\(folder == nil ? 0 : 1)", "k\(keys.count)"] + tried + ["\(Pose.allCases.filter { load($0.file) != nil }.count)"]).joined(separator: " ")
    }()

    static func save(_ data: Data, as name: String) {
        try? data.write(to: own.appending(path: name), options: .atomic)
        if let folder { try? data.write(to: folder.appending(path: name), options: .atomic); return }
        for group in keys {
            let item: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "alike", kSecAttrAccount: name, kSecAttrAccessGroup: group]
            SecItemDelete(item as CFDictionary)
            SecItemAdd(item.merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock]) { $1 } as CFDictionary, nil)
        }
    }

    /// What a widget did, read by the simulator run.
    static func note(_ text: String) {
        #if DEBUG
        guard let url = (folder ?? own).appending(path: "notes.txt") as URL? else { return }
        let old = (try? Data(contentsOf: url)) ?? Data()
        try? (old + Data("\(Date.now.formatted(date: .omitted, time: .standard)) \(text)\n".utf8)).write(to: url)
        #endif
    }

    static func drop(_ name: String) {
        try? FileManager.default.removeItem(at: own.appending(path: name))
        if let folder { try? FileManager.default.removeItem(at: folder.appending(path: name)) }
        for group in keys {
            SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: "alike", kSecAttrAccount: name, kSecAttrAccessGroup: group] as CFDictionary)
        }
    }

    static func load(_ name: String) -> Data? {
        if let folder, let data = try? Data(contentsOf: folder.appending(path: name)) { return data }
        for group in keys {
            var found: CFTypeRef?
            let ask: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "alike", kSecAttrAccount: name, kSecAttrAccessGroup: group, kSecReturnData: true]
            if SecItemCopyMatching(ask as CFDictionary, &found) == errSecSuccess, let data = found as? Data { return data }
        }
        if let data = try? Data(contentsOf: own.appending(path: name)) { return data }
        return Bundle.main.url(forResource: name, withExtension: nil, subdirectory: "Mine").flatMap { try? Data(contentsOf: $0) }   // put in by hand before signing
    }

    private static var groups: [String] {
        var all = (entitlement("com.apple.security.application-groups") as? [String]) ?? []
        all += (Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String]) ?? []
        if let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"), let raw = try? Data(contentsOf: url),
           let a = raw.range(of: Data("<?xml".utf8)), let b = raw.range(of: Data("</plist>".utf8)),
           let list = try? PropertyListSerialization.propertyList(from: raw[a.lowerBound..<b.upperBound], format: nil) as? [String: Any],
           let rights = list["Entitlements"] as? [String: Any] {
            all += (rights["com.apple.security.application-groups"] as? [String]) ?? []
        }
        return Array(Set(all)).sorted() + ["group.com.justpainful.alike"]
    }

    private static func entitlement(_ name: String) -> Any? {
        typealias Make = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
        typealias Read = @convention(c) (CFTypeRef, CFString, UnsafeMutableRawPointer?) -> Unmanaged<CFTypeRef>?
        let all = UnsafeMutableRawPointer(bitPattern: -2)
        guard let a = dlsym(all, "SecTaskCreateFromSelf"), let b = dlsym(all, "SecTaskCopyValueForEntitlement"),
              let task = unsafeBitCast(a, to: Make.self)(nil)?.takeRetainedValue() else { return nil }
        return unsafeBitCast(b, to: Read.self)(task, name as CFString, nil)?.takeRetainedValue()
    }
}

// MARK: What the app keeps

enum Mood: Int, Codable, CaseIterable, Identifiable {
    case calm, happy, tired, angry
    var id: Int { rawValue }
    var name: String { ["رايق", "مبسوط", "تعبان", "معصب"][rawValue] }
    var colour: Color { [Color(hex: 0x34C759), Color(hex: 0xFFCC00), Color(hex: 0x5AC8FA), Color(hex: 0xFF6259)][rawValue] }
    var pose: Pose { [.calm, .happy, .tired, .angry][rawValue] }
}

/// The faces drawn ahead of time, for the widgets and the pages.
enum Pose: String, Codable, CaseIterable {
    case calm, happy, tired, angry, sleepy, wink, focus, wow
    var file: String { "face-\(rawValue)" }
    /// Apple's own reactions that say this, best first.
    var moves: [String] {
        switch self {
        case .calm: ["happy", "pleasant_neutral", "yearbook"]
        case .happy: ["big_happy", "smiling_face_with_open_mouth_and_smiling_eyes", "happy"]
        case .tired: ["yawn", "slightly_frowning_face"]
        case .angry: ["face_with_steam_from_nose", "pouting_face", "annoyed"]
        case .sleepy: ["sleeping_face", "yawn"]
        case .wink: ["wink", "winking_face"]
        case .focus: ["thinking_face", "one_raised_eyebrow"]
        case .wow: ["surprise", "hushed_face"]
        }
    }
}

struct Exam: Codable, Identifiable, Hashable {
    var id = UUID()
    var subject = ""
    var note = ""
    var day = Day.key(.now)
}

struct Week: Codable, Equatable {
    /// Minutes after midnight for each lesson, and how long one lasts.
    var starts = [435, 485, 535, 605, 655, 705, 755]
    var length = 50
    /// Keyed by weekday, 1 is Sunday.
    var days: [String: [String]] = [:]
    var isEmpty: Bool { days.values.allSatisfy { $0.allSatisfy(\.isEmpty) } }
}

struct Lesson: Hashable {
    var index: Int
    var subject: String
    var start: Date
    var end: Date
    var exam: Exam?
    var turn: String { "الحصة " + ["الأولى", "الثانية", "الثالثة", "الرابعة", "الخامسة", "السادسة", "السابعة", "الثامنة", "التاسعة", "العاشرة"][min(index, 9)] }
    var title: String { exam == nil ? subject : "اختبار " + subject }
}

struct Life: Codable, Equatable {
    var name = ""
    var week = Week()
    var exams: [Exam] = []
    var moods: [String: Mood] = [:]
    var bed = 22 * 60 + 30
    var nightly = false
    var nightlyAt = 21 * 60
    /// Name of the sticker the owner chose for the face widget. Empty: the face goes with the day.
    var look = ""

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? name
        week = try c.decodeIfPresent(Week.self, forKey: .week) ?? week
        exams = try c.decodeIfPresent([Exam].self, forKey: .exams) ?? exams
        moods = try c.decodeIfPresent([String: Mood].self, forKey: .moods) ?? moods
        bed = try c.decodeIfPresent(Int.self, forKey: .bed) ?? bed
        nightly = try c.decodeIfPresent(Bool.self, forKey: .nightly) ?? nightly
        nightlyAt = try c.decodeIfPresent(Int.self, forKey: .nightlyAt) ?? nightlyAt
        look = try c.decodeIfPresent(String.self, forKey: .look) ?? look
    }

    private static var backup: URL { URL.documentsDirectory.appending(path: "life.json") }
    static func read() -> Life? {
        let raw = Shared.load("life.json") ?? (try? Data(contentsOf: backup))
        return raw.flatMap { try? JSONDecoder().decode(Life.self, from: $0) }
    }
    func write() {
        guard let raw = try? JSONEncoder().encode(self) else { return }
        Shared.save(raw, as: "life.json")
        try? raw.write(to: Self.backup, options: .atomic)
    }
}

// MARK: Days and times

enum Day {
    static let calendar: Calendar = { var c = Calendar(identifier: .gregorian); c.locale = Locale(identifier: "ar"); return c }()
    static func key(_ date: Date) -> String {
        let p = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", locale: Locale(identifier: "en_US_POSIX"), p.year!, p.month!, p.day!)
    }
    static func date(_ key: String) -> Date {
        let p = key.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) ?? .now : .now
    }
    static func at(_ minutes: Int, on date: Date) -> Date { calendar.date(byAdding: .minute, value: minutes, to: calendar.startOfDay(for: date))! }
    static func minutes(_ date: Date) -> Int { let p = calendar.dateComponents([.hour, .minute], from: date); return p.hour! * 60 + p.minute! }
    static func clock(_ minutes: Int) -> String { String(format: "%d:%02d", locale: Locale(identifier: "en_US_POSIX"), (minutes / 60 + 11) % 12 + 1, minutes % 60) }
    static func clock(_ date: Date) -> String { clock(minutes(date)) }
    static let names = ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"]
    static let months = ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو", "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"]
    static func name(_ date: Date) -> String { names[calendar.component(.weekday, from: date) - 1] }
    /// اليوم الخميس، بكرا الجمعة، يوم الأحد
    static func title(_ date: Date, from now: Date) -> String {
        let gap = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        return (gap == 0 ? "اليوم " : gap == 1 ? "بكرا " : "يوم ") + name(date)
    }
}

/// One thing worth saying now: three lines and the face that goes with them.
struct Headline {
    var top: String
    var big: String
    var bottom: String
    var exam = false
}

extension Life {
    func lessons(on date: Date) -> [Lesson] {
        let subjects = week.days["\(Day.calendar.component(.weekday, from: date))"] ?? [], key = Day.key(date)
        return subjects.enumerated().compactMap { i, name in
            guard !name.isEmpty, i < week.starts.count else { return nil }
            let exam = exams.first { $0.day == key && !$0.subject.isEmpty && (name.contains($0.subject) || $0.subject.contains(name)) }
            return Lesson(index: i, subject: name, start: Day.at(week.starts[i], on: date), end: Day.at(week.starts[i] + week.length, on: date), exam: exam)
        }
    }

    /// Today while there are lessons left, then the next day that has any.
    func nextDay(_ now: Date) -> (day: Date, lessons: [Lesson])? {
        for i in 0..<8 {
            guard let day = Day.calendar.date(byAdding: .day, value: i, to: now) else { continue }
            let all = lessons(on: day)
            if let last = all.last, last.end > now { return (day, all) }
        }
        return nil
    }

    func headline(_ now: Date) -> Headline {
        guard let (day, all) = nextDay(now) else {
            return Headline(top: "Alike", big: "حط جدولك", bottom: "من صفحة يومي")
        }
        let today = Day.calendar.isDate(day, inSameDayAs: now)
        let left = all.filter { $0.end > now }
        if today, let here = left.first, here.start <= now {
            return Headline(top: "الحين، " + here.turn, big: here.title, bottom: "تخلص " + Day.clock(here.end), exam: here.exam != nil)
        }
        let one = left.first { $0.exam != nil } ?? left[0]
        let when = today ? "" : Day.title(day, from: now).hasPrefix("بكرا") ? "بكرا، " : Day.name(day) + "، "
        return Headline(top: when + one.turn, big: one.title, bottom: "الساعة " + Day.clock(one.start), exam: one.exam != nil)
    }

    func asleep(_ now: Date) -> Bool { let m = Day.minutes(now); return m >= bed || (m < 5 * 60 && m + 24 * 60 >= bed) }

    func pose(_ now: Date) -> Pose {
        if asleep(now) { return .sleepy }
        if let mood = moods[Day.key(now)] { return mood.pose }
        if headline(now).exam { return .focus }
        if lessons(on: now).isEmpty { return .happy }
        return [.calm, .wink, .happy, .calm][Day.calendar.component(.hour, from: now) % 4]
    }

    /// What the Memoji says on the first page.
    func words(_ now: Date) -> String {
        if asleep(now) { return "الوقت متأخر، نم وارتاح" }
        let h = headline(now)
        if week.isEmpty { return "أهلًا، حط جدولك من صفحة يومي" }
        if h.exam {
            if h.top.hasPrefix("الحين") { return "ركز، أنت قدها" }
            let parts = h.top.components(separatedBy: "، ")
            return parts.count > 1 ? "\(parts[0]) \(h.big)، راجع بدري" : "\(h.big) \(h.bottom)، موفق"
        }
        return h.top.hasPrefix("الحين") ? "\(h.big)، \(h.bottom)" : "\(h.top): \(h.big)"
    }

    /// Moments the widgets change by themselves, for a day and a half.
    func turns(after now: Date) -> [Date] {
        var all = [now]
        for i in 0..<2 {
            guard let day = Day.calendar.date(byAdding: .day, value: i, to: now) else { continue }
            for l in lessons(on: day) { all += [l.start, l.end] }
            all += [5 * 60, 14 * 60, 17 * 60, 20 * 60, bed].map { Day.at($0, on: day) } + [Day.calendar.startOfDay(for: day)]
        }
        return Array(Set(all.filter { $0 >= now })).sorted()
    }
}

/// A symbol for a school subject, found by a word in its name.
func symbol(for subject: String) -> String {
    let known = [("رياضي", "plus.forwardslash.minus"), ("رياضة", "figure.run"), ("جليز", "character.book.closed.fill"), ("كيم", "flask.fill"), ("فيز", "atom"), ("أحياء", "leaf.fill"), ("احياء", "leaf.fill"),
                 ("قرآن", "book.fill"), ("قران", "book.fill"), ("إسلام", "book.fill"), ("بدني", "figure.run"), ("تقني", "desktopcomputer"), ("رقمي", "desktopcomputer"),
                 ("ناقد", "brain"), ("لغوي", "text.book.closed.fill"), ("عرب", "text.book.closed.fill"), ("تاريخ", "clock.fill"), ("جغراف", "globe"), ("فن", "paintbrush.fill")]
    return known.first { subject.contains($0.0) }?.1 ?? "studentdesk"
}

extension Color {
    init(hex: Int) { self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
    init(light: Int, dark: Int) {
        self.init(uiColor: UIColor { t in
            let h = t.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
        })
    }
    static let sky = Color(light: 0xCFE7FF, dark: 0x12365F)
    static let hero = Color(light: 0x0A7AFF, dark: 0x0A5FC4)
}

// MARK: Mood from a widget

struct LogMood: AppIntent {
    static let title: LocalizedStringResource = "سجل مزاجي"
    @Parameter(title: "المزاج") var mood: Int
    init() {}
    init(_ mood: Mood) { self.mood = mood.rawValue }
    func perform() async throws -> some IntentResult {
        var life = Life.read() ?? Life()
        life.moods[Day.key(.now)] = Mood(rawValue: mood)
        life.write()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

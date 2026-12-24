import SwiftUI

/// A ready outfit, put together from Apple's own clothes. Categories: 4 headwear, 5 eyewear, 34 outfit.
struct Outfit: Identifiable, Hashable {
    var name: String
    var detail: String
    var colour: Color
    var parts: [NSNumber: String]
    var colours: [NSNumber: [String]]
    var id: String { name }

    static let wizard = Outfit(name: "طقم الساحر", detail: "قبعة ساحر، نظارة دائرية، هودي أسود", colour: Color(hex: 0xC9A24A),
                               parts: [4: "mage", 5: "round", 34: "zipupHoodie"], colours: [4: ["Black"], 5: ["Black"], 34: ["Black"]])
    static let ready: [Outfit] = [
        wizard,
        Outfit(name: "الشتوي الأحمر", detail: "للبرد والطلعات", colour: Color(hex: 0xE5383B), parts: [4: "beanie", 34: "zipupHoodie"], colours: [4: ["Red"], 34: ["Red"]]),
        Outfit(name: "أصفر الويكند", detail: "رايق ومبسوط", colour: Color(hex: 0xF4C20D), parts: [4: "none", 34: "zipupHoodie"], colours: [34: ["Yellow"]]),
        Outfit(name: "أخضر الرحلة", detail: "للبر والكشتة", colour: Color(hex: 0x2FB35A), parts: [4: "bucketHat", 34: "zipupHoodie"], colours: [4: ["Olive"], 34: ["Green"]]),
        Outfit(name: "ثوب الجمعة", detail: "أبيض ونظيف", colour: Color(hex: 0xE9E4DA), parts: [4: "none", 34: "kandura"], colours: [34: ["White"]]),
        Outfit(name: "المدرسة", detail: "سويتر وقميص", colour: Color(hex: 0x0A84FF), parts: [4: "none", 34: "sweaterVest"], colours: [34: ["Blue"]]),
        Outfit(name: "رياضي", detail: "للملعب", colour: Color(hex: 0x30D158), parts: [4: "none", 34: "soccerJersey"], colours: [34: ["Green"]]),
        Outfit(name: "رسمي", detail: "بدلة وكرفتة", colour: Color(hex: 0x8E8E93), parts: [4: "none", 34: "suit"], colours: [34: ["Black"]]),
    ]
    static func named(_ name: String) -> Outfit? { ready.first { $0.name == name } }
}

/// The ready outfits, and the wardrobe that changes them by itself through the day.
struct OutfitsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Model.self) private var model
    @State private var pictures: [String: UIImage] = [:]
    @State private var failed = false
    @State private var wearingNow: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    hero
                    Text("أطقمك").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
                    ForEach(Outfit.ready.dropFirst()) { row($0) }
                    NavigationLink { WardrobeView() } label: {
                        Label("الدولاب الذكي", systemImage: "tshirt.fill").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 14)
                    }
                    .buttonStyle(.glass)
                }
                .padding(.horizontal, 20).padding(.bottom, 20)
            }
            .navigationTitle("أطقم جاهزة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق", systemImage: "xmark") { dismiss() } } }
            .alert("ما قدرت ألبسه", isPresented: $failed) { Button("تم") {} } message: { Text("جرب مرة ثانية بعد ما يجهز وجهك") }
        }
        .task { await draw() }
    }

    private var hero: some View {
        let one = Outfit.wizard
        return ZStack(alignment: .bottomLeading) {
            RadialGradient(colors: [Color(hex: 0x5C0F1A), Color(hex: 0x1A0B10), Color(hex: 0x0B0608)], center: .bottomLeading, startRadius: 10, endRadius: 320)
            if let p = pictures[one.name] { Image(uiImage: p).resizable().scaledToFit().frame(height: 200).offset(x: -6) }
            VStack(alignment: .trailing, spacing: 6) {
                Text("جديد للمسلسل").font(.footnote.weight(.semibold)).foregroundStyle(one.colour)
                Text(one.name).font(.title.weight(.bold))
                Text(one.detail).font(.subheadline).foregroundStyle(Color(hex: 0xD8C9C0)).multilineTextAlignment(.trailing)
                Button(model.wearing == one.name ? "لابسه" : "البسه الحين") { put(one) }
                    .buttonStyle(.glassProminent).tint(one.colour).foregroundStyle(Color(hex: 0x1A0B10)).disabled(model.wearing == one.name)
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: 220)
        .clipShape(.rect(cornerRadius: 28))
        .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(one.colour.opacity(0.4), lineWidth: 0.5))
    }

    private func row(_ one: Outfit) -> some View {
        HStack(spacing: 12) {
            Group {
                if let p = pictures[one.name] { Image(uiImage: p).resizable().scaledToFit() } else { ProgressView() }
            }
            .frame(width: 84, height: 92)
            VStack(alignment: .leading, spacing: 2) {
                Text(one.name).font(.headline)
                Text(one.detail).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button(model.wearing == one.name ? "لابسه" : "البسه") { put(one) }
                .buttonStyle(.glassProminent).tint(one.colour).disabled(model.wearing == one.name)
        }
        .padding(.trailing, 14)
        .background(LinearGradient(colors: [Color(.secondarySystemGroupedBackground), one.colour.opacity(0.28)], startPoint: .leading, endPoint: .trailing), in: .rect(cornerRadius: 24))
    }

    private func put(_ one: Outfit) {
        withAnimation(.snappy) { if !model.wear(one) { failed = true } }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// A picture of the owner in each outfit, before wearing it.
    private func draw() async {
        guard let base = model.faces.first(where: { $0.id == model.current }) else { return }
        let name = Pose.calm.moves.first(where: model.reactions.contains) ?? model.reactions.first ?? ""
        for one in Outfit.ready where pictures[one.name] == nil {
            if Task.isCancelled { return }
            let data = model.faces.first { $0.root == base.root && $0.name == one.name }?.data ?? Engine.shared.dress(base.data, parts: one.parts, colours: one.colours)
            if let data, let p = await Faces.shared.move(name, of: data) { withAnimation(.snappy) { pictures[one.name] = p } }
        }
    }
}

/// Changes the outfit by itself through the day. Weekends get their own.
struct WardrobeView: View {
    @AppStorage("wardrobe.on") private var on = false
    @AppStorage("wardrobe.plan") private var plan = Wardrobe.defaultPlan

    var body: some View {
        Form {
            Section { Toggle("يبدل لبسي لحاله", isOn: $on) } footer: { Text("كل ما تفتح التطبيق أو يتغير وقتك، يلبس وجهك الطقم اللي يناسب الوقت. يطلع كذا في الودجت بعد.") }
            Section("يومي") {
                ForEach(Wardrobe.slots, id: \.key) { slot in
                    Picker(slot.title, selection: Binding(get: { Wardrobe.read(plan)[slot.key] ?? "" }, set: { plan = Wardrobe.write(plan, slot.key, $0) })) {
                        Text("بدون").tag("")
                        ForEach(Outfit.ready) { Text($0.name).tag($0.name) }
                    }
                }
            }
        }
        .navigationTitle("الدولاب الذكي")
        .disabled(false)
    }
}

/// Which outfit goes with which part of the day, kept as a short text.
enum Wardrobe {
    struct Slot { var key: String; var title: String; var from: Int }
    static let slots = [
        Slot(key: "school", title: "الصبح (المدرسة)", from: 6 * 60),
        Slot(key: "after", title: "بعد الدوام", from: 13 * 60 + 30),
        Slot(key: "evening", title: "العصر والطلعات", from: 17 * 60),
        Slot(key: "night", title: "الليل", from: 21 * 60),
        Slot(key: "weekend", title: "الويكند", from: 0),
    ]
    static let defaultPlan = "school=المدرسة;after=أصفر الويكند;evening=أخضر الرحلة;night=طقم الساحر;weekend=أصفر الويكند"

    static func read(_ plan: String) -> [String: String] {
        Dictionary(plan.split(separator: ";").compactMap { pair in
            let p = pair.split(separator: "=", maxSplits: 1).map(String.init)
            return p.count == 2 ? (p[0], p[1]) : nil
        }, uniquingKeysWith: { a, _ in a })
    }
    static func write(_ plan: String, _ key: String, _ value: String) -> String {
        var all = read(plan); all[key] = value
        return slots.map { "\($0.key)=\(all[$0.key] ?? "")" }.joined(separator: ";")
    }

    /// The outfit for this moment, if the wardrobe is on.
    static func now(_ date: Date = .now) -> Outfit? {
        let kept = UserDefaults.standard
        guard kept.bool(forKey: "wardrobe.on") else { return nil }
        let plan = read(kept.string(forKey: "wardrobe.plan") ?? defaultPlan)
        let weekday = Day.calendar.component(.weekday, from: date)
        if weekday == 6 || weekday == 7, let name = plan["weekend"], !name.isEmpty { return Outfit.named(name) }   // Friday and Saturday
        let minute = Day.calendar.component(.hour, from: date) * 60 + Day.calendar.component(.minute, from: date)
        let slot = slots.dropLast().last { $0.from <= minute } ?? slots[3]
        return plan[slot.key].flatMap { $0.isEmpty ? nil : Outfit.named($0) }
    }
}

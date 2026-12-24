import SwiftUI

struct MoodPage: View {
    @Environment(Store.self) private var store
    @State private var month = Date.now
    @State private var picked = Day.key(.now)
    @State private var refused = false

    var body: some View {
        @Bindable var store = store
        let parts = Day.calendar.dateComponents([.year, .month], from: month)
        let first = Day.calendar.date(from: parts)!
        let days = Day.calendar.range(of: .day, in: .month, for: first)!.count
        let lead = Day.calendar.component(.weekday, from: first) - 1
        let prefix = String(Day.key(first).prefix(8)), count = store.life.moods.keys.filter { $0.hasPrefix(prefix) }.count
        let today = Day.key(.now)
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 12) {
                        HStack {
                            Button("الشهر السابق", systemImage: "chevron.backward") { move(-1) }
                            Spacer()
                            Text("\(Day.months[parts.month! - 1]) \(String(parts.year!))").font(.headline)
                            Spacer()
                            Button("الشهر الجاي", systemImage: "chevron.forward") { move(1) }.disabled(prefix >= String(today.prefix(8)))
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 9) {
                            ForEach(["ح", "ن", "ث", "ر", "خ", "ج", "س"], id: \.self) { Text($0).font(.footnote.weight(.semibold)).foregroundStyle(.secondary) }
                            ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: 1) }
                            ForEach(1...days, id: \.self) { n in cell(n, key: prefix + (n < 10 ? "0\(n)" : "\(n)"), today: today) }
                        }
                        HStack(spacing: 18) {
                            ForEach(Mood.allCases) { mood in
                                HStack(spacing: 6) { Circle().fill(mood.colour).frame(width: 11); Text(mood.name) }
                            }
                        }
                        .font(.subheadline)
                        .padding(.top, 4)
                    }
                    .padding(.vertical, 6)
                } header: { Text("\(count) يوم مسجل").font(.body).textCase(nil) }

                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(picked == today ? "كيف مزاجك اليوم؟" : "كيف كان مزاجك يوم \(Day.name(Day.date(picked)))؟").font(.headline)
                        HStack(spacing: 8) {
                            ForEach(Mood.allCases) { mood in
                                let on = store.life.moods[picked] == mood
                                Button { withAnimation(.snappy) { store.life.moods[picked] = on ? nil : mood } } label: {
                                    VStack(spacing: 6) {
                                        Face(pose: mood.pose).padding(8).background(mood.colour.opacity(on ? 0.9 : 0.25), in: .circle)
                                        Text(mood.name).font(.subheadline.weight(on ? .bold : .medium))
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                    }
                    .padding(.vertical, 6)
                    .sensoryFeedback(.selection, trigger: store.life.moods)
                }

                Section {
                    Toggle(isOn: nightly) { Label("ذكرني", systemImage: "bell.fill").fontWeight(.semibold) }
                    if store.life.nightly {
                        DatePicker("كل ليلة الساعة", selection: Binding { Day.at(store.life.nightlyAt, on: .now) } set: { store.life.nightlyAt = Day.minutes($0) }, displayedComponents: .hourAndMinute)
                    }
                } footer: { Text("سؤال المزاج كل ليلة، وتنبيه قبل كل اختبار بيوم.") }
            }
            .navigationTitle("مزاجي")
            .alert("التنبيهات مقفلة", isPresented: $refused) {
                Button("افتح الإعدادات") { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }
                Button("إلغاء", role: .cancel) {}
            } message: { Text("اسمح لتطبيق Alike بالتنبيهات من الإعدادات") }
        }
    }

    private var nightly: Binding<Bool> {
        Binding { store.life.nightly } set: { on in
            if !on { store.life.nightly = false; return }
            Task { if await Reminders.allow() { store.life.nightly = true } else { refused = true } }
        }
    }

    private func move(_ by: Int) { if let next = Day.calendar.date(byAdding: .month, value: by, to: month) { withAnimation(.snappy) { month = next } } }

    private func cell(_ n: Int, key: String, today: String) -> some View {
        let mood = store.life.moods[key]
        return Button { picked = key } label: {
            ZStack {
                if key == today {
                    Circle().fill(mood?.colour ?? .sky)
                    Face(pose: mood?.pose ?? .calm).padding(4)
                } else if let mood {
                    Circle().fill(mood.colour)
                    Text("\(n)").fontWeight(.semibold).foregroundStyle(Color(hex: 0x1C1C1E))
                } else {
                    Text("\(n)").foregroundStyle(.secondary)
                }
            }
            .frame(width: 40, height: 40)
            .overlay { if key == picked { Circle().strokeBorder(Color.accentColor, lineWidth: 2.5).padding(-3.5) } }
        }
        .buttonStyle(.plain)
        .disabled(key > today)
        .accessibilityLabel("\(n)، \(mood?.name ?? "ما سجلت")")
    }
}

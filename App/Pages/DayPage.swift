import SwiftUI
import UniformTypeIdentifiers

extension UTType { static let alike = UTType(exportedAs: "com.justpainful.alike.card") }

struct DayPage: View {
    @Environment(Store.self) private var store
    @State private var editing = false
    @State private var importing = false
    @State private var exam: Exam?
    @State private var moods = false
    @State private var studying = false

    var body: some View {
        TimelineView(.everyMinute) { time in
            NavigationStack {
                Group {
                    if let (day, all) = store.life.nextDay(time.date) { list(day, all, time.date) } else { empty }
                }
                .navigationTitle(store.life.nextDay(time.date).map { Day.title($0.day, from: time.date) } ?? "يومي")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("مزاجي", systemImage: "chart.bar.xaxis") { moods = true } }
                    ToolbarItem(placement: .topBarLeading) { Button("ذاكر معي", systemImage: "book.fill") { studying = true } }
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu("المزيد", systemImage: "ellipsis") {
                            Button("اختبار جديد", systemImage: "plus") { exam = Exam() }
                            Button("عدل الجدول", systemImage: "pencil") { editing = true }
                            Button("جيب جدول من ملف", systemImage: "square.and.arrow.down") { importing = true }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $editing) { WeekEditor(week: store.life.week, bed: store.life.bed) }
        .sheet(item: $exam) { ExamEditor(exam: $0) }
        .sheet(isPresented: $moods) { MoodPage() }
        .sheet(isPresented: $studying) { StudyView() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.alike, .json, .data]) { if case .success(let url) = $0 { store.open(url) } }
        .task {
            if CommandLine.arguments.contains("-week") { editing = true }
            if CommandLine.arguments.contains("-study") { try? await Task.sleep(for: .seconds(3)); studying = true }
        }
    }

    private var empty: some View {
        ContentUnavailableView {
            VStack(spacing: 16) { Face(pose: .wow).frame(width: 150, height: 150); Text("حط جدولك") }
        } description: {
            Text("مرة وحدة، وبعدها وجهك يذكرك بكل حصة واختبار")
        } actions: {
            Button { editing = true } label: { Label("اكتب الجدول", systemImage: "pencil").frame(minWidth: 200) }.buttonStyle(.glassProminent)
            Button { importing = true } label: { Label("جيبه من ملف", systemImage: "square.and.arrow.down").frame(minWidth: 200) }.buttonStyle(.glass)
        }
        .controlSize(.large)
    }

    private func list(_ day: Date, _ all: [Lesson], _ now: Date) -> some View {
        let coming = store.life.exams.filter { $0.day >= Day.key(now) }.sorted { $0.day < $1.day }
        return List {
            Section {
                NextCard(entry: Snapshot(date: now, life: store.life))
                    .padding(.top, 8)
                    .frame(height: 124)
                    .listRowBackground(Color.hero)
            } header: {
                Text("\(all.count) حصص، وتطلع \(Day.clock(all.last!.end))").font(.body).textCase(nil)
            }
            Section {
                ForEach(all, id: \.index) { l in
                    let past = l.end <= now, here = l.start <= now && !past
                    HStack {
                        Label { Text(l.subject).fontWeight(here ? .bold : .semibold) } icon: { Image(systemName: symbol(for: l.subject)).foregroundStyle(Color.accentColor) }
                        Spacer()
                        if l.exam != nil { Text("اختبار").font(.footnote.bold()).padding(.horizontal, 10).padding(.vertical, 4).background(Color.accentColor.opacity(0.18), in: .capsule) }
                        Text(here ? "الحين" : Day.clock(l.start)).monospacedDigit().foregroundStyle(here ? Color.accentColor : .secondary)
                    }
                    .foregroundStyle(l.exam != nil ? Color.accentColor : .primary)
                    .opacity(past ? 0.4 : 1)
                    .frame(minHeight: 34)
                }
            }
            Section("الاختبارات") {
                ForEach(coming) { one in
                    Button { exam = one } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(one.subject).fontWeight(.semibold)
                                if !one.note.isEmpty { Text(one.note).font(.subheadline).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            Text(Day.title(Day.date(one.day), from: now)).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(.primary)
                    .swipeActions { Button("احذف", systemImage: "trash", role: .destructive) { store.life.exams.removeAll { $0.id == one.id } } }
                }
                Button("اختبار جديد", systemImage: "plus") { exam = Exam() }
            }
        }
    }
}

/// The week, one day at a time.
struct WeekEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Store.self) private var store
    @State var week: Week
    @State var bed: Int
    @State private var day = 1
    @FocusState private var focus: Int?

    var body: some View {
        NavigationStack {
            Form {
                Picker("اليوم", selection: $day) {
                    ForEach(1...7, id: \.self) { Text(Day.names[$0 - 1].replacingOccurrences(of: "ال", with: "", options: .anchored)).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(.init())
                Section {
                    ForEach(week.starts.indices, id: \.self) { i in
                        HStack {
                            TextField("الحصة \(i + 1)", text: subject(i))
                                .focused($focus, equals: i)
                                .submitLabel(i == week.starts.count - 1 ? .done : .next)
                                .onSubmit { focus = i + 1 < week.starts.count ? i + 1 : nil }
                            DatePicker("بداية الحصة \(i + 1)", selection: time($week.starts[i]), displayedComponents: .hourAndMinute).labelsHidden()
                        }
                    }
                } header: { Text(Day.names[day - 1]) } footer: { Text("الأوقات وحدة لكل الأيام. خل الحصة فاضية إذا ما عندك.") }
                Section {
                    Stepper("طول الحصة \(week.length) دقيقة", value: $week.length, in: 20...120, step: 5)
                    Stepper("عدد الحصص \(week.starts.count)", value: count, in: 1...10)
                    DatePicker("وقت نومي", selection: time($bed), displayedComponents: .hourAndMinute)
                }
            }
            .navigationTitle("الجدول")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("حفظ", systemImage: "checkmark") { save() } }
            }
        }
    }

    private func save() {
        var next = store.life
        next.week = week
        next.bed = bed < 12 * 60 ? bed + 24 * 60 : bed                       // after midnight belongs to the night before
        store.life = next
        dismiss()
    }

    private func subject(_ i: Int) -> Binding<String> {
        Binding { let all = week.days["\(day)"] ?? []; return i < all.count ? all[i] : "" } set: { text in
            var all = week.days["\(day)"] ?? []
            while all.count <= i { all.append("") }
            all[i] = text
            week.days["\(day)"] = all
        }
    }
    private func time(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding { Day.at(minutes.wrappedValue % (24 * 60), on: .now) } set: { minutes.wrappedValue = Day.minutes($0) }
    }
    private var count: Binding<Int> {
        Binding { week.starts.count } set: { new in
            while week.starts.count > new { week.starts.removeLast() }
            while week.starts.count < new { week.starts.append((week.starts.last ?? 420) + week.length) }
        }
    }
}

struct ExamEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Store.self) private var store
    @State var exam: Exam

    var body: some View {
        let known = Array(Set(store.life.week.days.values.flatMap { $0 })).filter { !$0.isEmpty }.sorted()
        NavigationStack {
            Form {
                Section {
                    TextField("المادة", text: $exam.subject)
                    if !known.isEmpty {
                        ScrollView(.horizontal) {
                            HStack { ForEach(known, id: \.self) { one in Button(one) { exam.subject = one }.buttonStyle(.bordered).buttonBorderShape(.capsule).tint(exam.subject == one ? .accentColor : .secondary) } }
                        }
                        .scrollIndicators(.hidden)
                    }
                    TextField("وش داخل فيه؟", text: $exam.note)
                }
                DatePicker("اليوم", selection: Binding { Day.date(exam.day) } set: { exam.day = Day.key($0) }, displayedComponents: .date).datePickerStyle(.graphical)
            }
            .navigationTitle("اختبار")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ", systemImage: "checkmark") {
                        if let i = store.life.exams.firstIndex(where: { $0.id == exam.id }) { store.life.exams[i] = exam } else { store.life.exams.append(exam) }
                        dismiss()
                    }
                    .disabled(exam.subject.isEmpty)
                }
            }
        }
    }
}

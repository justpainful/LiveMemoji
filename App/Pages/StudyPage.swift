import SwiftUI

/// Study rounds with the face keeping you company: rings that fill as you go, a short break between rounds,
/// and the same clock on the island and the lock screen.
struct StudyView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Store.self) private var store
    @Environment(Model.self) private var model
    @AppStorage("study.rounds") private var rounds = 4
    @AppStorage("study.minutes") private var minutes = 25
    @AppStorage("study.mode") private var mode = Mode.cheer.rawValue
    @AppStorage("study.subject") private var subject = ""
    @AppStorage("study.until") private var untilStamp = 0.0
    @AppStorage("study.round") private var round = 0
    @AppStorage("study.resting") private var resting = false

    enum Mode: Int, CaseIterable { case cheer, quiet, along
        var title: String { ["يشجعني", "ساكت", "يذاكر معي"][rawValue] }
    }

    private let green = Color(hex: 0x30D158)
    private var until: Date? { untilStamp > 0 ? Date(timeIntervalSince1970: untilStamp) : nil }
    private var going: Bool { until != nil }

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { time in
                ScrollView {
                    VStack(spacing: 16) {
                        companion
                        rings(time.date)
                        if !going {
                            TextField("وش بتذاكر؟", text: $subject).textFieldStyle(.roundedBorder).multilineTextAlignment(.center)
                            Stepper("\(rounds) جلسات", value: $rounds, in: 1...8)
                            Stepper("\(minutes) دقيقة للجلسة", value: $minutes, in: 5...60, step: 5)
                        } else {
                            Label(subject.isEmpty ? "مذاكرة" : subject, systemImage: "book.fill").font(.headline).foregroundStyle(green)
                        }
                        Picker("كيف يكون معك", selection: $mode) { ForEach(Mode.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) } }.pickerStyle(.segmented)
                        controls
                    }
                    .padding(.horizontal, 20).padding(.bottom, 20)
                }
                .onChange(of: time.date) { tick(time.date) }
            }
            .navigationTitle("ذاكر معي")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق", systemImage: "xmark") { dismiss() } } }
        }
    }

    private var companion: some View {
        ZStack(alignment: .bottom) {
            RadialGradient(colors: [Color(hex: 0x0F3B24), Color(hex: 0x06140C)], center: .bottom, startRadius: 10, endRadius: 260)
            Face(pose: resting ? .happy : (going ? .focus : .calm)).frame(height: 170).offset(y: 8)
            Image(systemName: "book.fill").font(.system(size: 30)).foregroundStyle(green).shadow(color: green.opacity(0.6), radius: 10).offset(x: 46, y: -10)
                .symbolEffect(.bounce, value: round)
        }
        .frame(height: 180).clipShape(.rect(cornerRadius: 26))
        .overlay(alignment: .topLeading) {
            if going, Mode(rawValue: mode) != .quiet {
                Text(cheer).font(.subheadline.weight(.semibold)).padding(.horizontal, 12).padding(.vertical, 8).glassEffect().padding(12)
                    .transition(.scale.combined(with: .opacity))
            }
        }
    }

    private var cheer: String {
        if resting { return "استراحة، اشرب موية 💧" }
        if Mode(rawValue: mode) == .along { return "أنا أذاكر معك، لا تطالع الجوال 👀" }
        return ["كفو، كمل 💪", "باقي شوي", "أنت قدها", "ركز ركز 🔥"][round % 4]
    }

    private func rings(_ now: Date) -> some View {
        let total = Double(resting ? 5 * 60 : minutes * 60)
        let left = until.map { max(0, $0.timeIntervalSince(now)) } ?? total
        let part = going ? 1 - left / total : 0
        return ZStack {
            ForEach(0..<min(rounds, 4), id: \.self) { i in
                let r = 104 - Double(i) * 16, filled = i < round ? 1 : (i == round ? part : 0)
                Circle().stroke(Color.white.opacity(0.1), lineWidth: 11).frame(width: r * 2, height: r * 2)
                Circle().trim(from: 0, to: filled).stroke(green, style: StrokeStyle(lineWidth: 11, lineCap: .round))
                    .rotationEffect(.degrees(-90)).frame(width: r * 2, height: r * 2)
                    .shadow(color: green.opacity(0.4), radius: 6)
            }
            VStack(spacing: 2) {
                Text(Duration.seconds(left), format: .time(pattern: .minuteSecond)).font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                Text(resting ? "استراحة" : "الجلسة \(min(round + 1, rounds)) من \(rounds)").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .frame(height: 230)
        .animation(.smooth, value: part)
    }

    private var controls: some View {
        HStack(spacing: 14) {
            if going {
                Button("خلصت", systemImage: "checkmark") { stop(done: true) }.buttonStyle(.glass).controlSize(.large)
                Button("وقف", systemImage: "stop.fill") { stop(done: false) }.buttonStyle(.glassProminent).tint(.red).controlSize(.large)
            } else {
                Button { begin() } label: { Label("ابدأ", systemImage: "play.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(.glassProminent).tint(green).controlSize(.extraLarge).font(.headline)
            }
        }
    }

    private var state: IslandAttributes.ContentState {
        IslandAttributes.ContentState(title: resting ? "استراحة" : (subject.isEmpty ? "مذاكرة" : subject),
                                      detail: resting ? "خمس دقايق وترجع" : "الجلسة \(min(round + 1, rounds)) من \(rounds)",
                                      until: until, round: round, rounds: rounds, face: resting ? Pose.happy.file : Pose.focus.file)
    }

    private func begin() {
        round = 0; resting = false
        untilStamp = Date.now.addingTimeInterval(Double(minutes * 60)).timeIntervalSince1970
        IslandControl.start(.study, colour: 0x30D158, state, stale: until)
        if let until { IslandControl.notify("study", title: "خلصت الجلسة 🎉", body: "خذ استراحة خمس دقايق", at: until) }
        if let any = model.reactions.first(where: { $0.contains("thumb") || $0.contains("happy") }) { model.react(any) }
    }

    /// Moves to a break or the next round when the clock runs out.
    private func tick(_ now: Date) {
        guard let until, now >= until else { return }
        if resting {
            resting = false; untilStamp = now.addingTimeInterval(Double(minutes * 60)).timeIntervalSince1970
            IslandControl.update(.study, state, alert: "يلا الجلسة الجاية")
            if let next = self.until { IslandControl.notify("study", title: "خلصت الاستراحة", body: "يلا الجلسة الجاية", at: next) }
        } else {
            round += 1
            if round >= rounds { stop(done: true); return }
            resting = true; untilStamp = now.addingTimeInterval(5 * 60).timeIntervalSince1970
            IslandControl.update(.study, state, alert: "استراحة خمس دقايق")
            if let next = self.until { IslandControl.notify("study", title: "خلصت الاستراحة", body: "يلا الجلسة الجاية", at: next) }
        }
    }

    private func stop(done: Bool) {
        untilStamp = 0; resting = false
        if done { round = rounds }
        IslandControl.unnotify("study")
        IslandControl.end(.study)
        if done, let any = model.reactions.first(where: { $0.contains("party") || $0.contains("big_happy") }) { model.react(any) }
    }
}

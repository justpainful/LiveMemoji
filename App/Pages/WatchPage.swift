import SwiftUI
import AVFoundation

/// The face sits on the sofa and watches a series with you: it reacts when you tap, or to the sound in the room,
/// keeps the minute of each reaction, and can remind you before the next episode. It never says what happens.
struct WatchView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Model.self) private var model
    @AppStorage("watch.show") private var show = "هاري بوتر"
    @AppStorage("watch.episode") private var episode = 1
    @AppStorage("watch.started") private var started = 0.0
    @AppStorage("watch.next") private var nextStamp = 0.0
    @State private var marks: [Mark] = []
    @State private var ears = Ears()
    @State private var reminding = false
    @State private var card: URL?
    @State private var friend: UIImage?

    struct Mark: Identifiable { var id = UUID(); var minute: Int; var symbol: String }

    private struct Feel: Identifiable {
        var symbol: String, title: String, sticker: Sticker
        var id: String { symbol }
    }
    private let feels = [
        Feel(symbol: "face.smiling.inverse", title: "ضحك", sticker: .laugh),
        Feel(symbol: "exclamationmark.2", title: "صدمة", sticker: Sticker(word: "صدمة", names: ["face_screaming_in_fear", "exploding_head", "surprise"], hints: ["scream", "explod", "surpris"])),
        Feel(symbol: "eye.slash.fill", title: "خوف", sticker: .peek),
        Feel(symbol: "heart.fill", title: "حب", sticker: .kiss),
    ]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { time in
            ZStack {
                LinearGradient(colors: [.black.opacity(0.55), .clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                MemojiStage().frame(height: 380).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 120)
                if let friend {                                              // Claude's character, watching on the same sofa
                    Image(uiImage: friend).resizable().scaledToFit().frame(height: 170)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)   // the side away from the buttons
                        .padding(.bottom, 130).padding(.leading, 2)
                        .transition(.scale.combined(with: .opacity))
                }
                VStack(spacing: 0) {
                    top(time.date)
                    Spacer()
                    bottom
                }
                .padding(.horizontal, 18)
                HStack { Spacer(); feelButtons }.padding(.trailing, 14)
            }
            .background { Image("WatchRoom").resizable().scaledToFill().ignoresSafeArea() }   // a background, so its width does not push the page wider
        }
        .preferredColorScheme(.dark)
        .onAppear { model.awake(true); if started == 0 { started = Date.now.timeIntervalSince1970 } }
        .onDisappear { ears.stop() }
        .task { await friendFeels(.whatever) }
        .onChange(of: ears.loud) { if ears.loud { feel(feels.randomElement()!) } }
        .sheet(isPresented: $reminding) { NextEpisode(show: show, episode: episode + 1, at: $nextStamp) }
    }

    private func top(_ now: Date) -> some View {
        HStack(alignment: .top) {
            Button { dismiss() } label: { Image(systemName: "chevron.down").frame(width: 44, height: 44) }.buttonStyle(.glass).buttonBorderShape(.circle)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                TextField("المسلسل", text: $show).font(.title2.weight(.bold)).multilineTextAlignment(.trailing)
                HStack(spacing: 8) {
                    Stepper("الحلقة \(episode)", value: $episode, in: 1...99).fixedSize()
                    Text(Duration.seconds(now.timeIntervalSince1970 - started), format: .time(pattern: .hourMinuteSecond)).monospacedDigit()
                        .padding(.horizontal, 10).padding(.vertical, 5).glassEffect()
                }
                .font(.subheadline)
            }
        }
        .padding(.top, 6)
    }

    private var feelButtons: some View {
        VStack(spacing: 12) {
            ForEach(feels) { one in
                Button { feel(one) } label: { Image(systemName: one.symbol).font(.title3).frame(width: 52, height: 52) }
                    .buttonStyle(.glass).buttonBorderShape(.circle)
                    .accessibilityLabel(one.title)
            }
        }
    }

    private var bottom: some View {
        VStack(spacing: 10) {
            if !marks.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(marks) { m in Label("\(m.minute)د", systemImage: m.symbol).font(.caption.weight(.semibold)).padding(.horizontal, 9).padding(.vertical, 6).glassEffect() }
                    }
                }
            }
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button(ears.on ? "يسمعك" : "خله يسمع", systemImage: ears.on ? "ear.fill" : "ear") { ears.on ? ears.stop() : ears.start() }
                    Button("نبهني", systemImage: "bell.fill") { reminding = true }
                    if let card { ShareLink(item: card) { Label("بطاقة الحلقة", systemImage: "square.and.arrow.up") } }
                    else { Button("خلصت", systemImage: "checkmark") { finish() } }
                }
                .buttonStyle(.glass).font(.subheadline.weight(.semibold))
            }
        }
        .padding(.bottom, 10)
    }

    private func feel(_ one: Feel) {
        let minute = Int((Date.now.timeIntervalSince1970 - started) / 60)
        withAnimation(.snappy) { marks.append(Mark(minute: minute, symbol: one.symbol)) }
        if let name = one.sticker.name(in: model.reactions) { model.react(name) }
        Task { try? await Task.sleep(for: .milliseconds(400)); await friendFeels(one.sticker) }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    /// Claude reacts too, a moment after you.
    private func friendFeels(_ sticker: Sticker) async {
        guard let claude = model.claude, let name = sticker.name(in: model.reactions) ?? model.reactions.first,
              let picture = await Faces.shared.move(name, of: claude.data) else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { friend = picture }
    }

    /// A card of the episode: how many times each feeling came, and no word about what happened.
    private func finish() {
        let counts = Dictionary(grouping: marks, by: \.symbol).mapValues(\.count)
        let art = VStack(spacing: 10) {
            Text(show).font(.system(size: 26, weight: .heavy))
            Text("شفت الحلقة \(episode)").font(.headline).opacity(0.85)
            Face(pose: .happy).frame(height: 170)
            HStack(spacing: 16) {
                ForEach(feels) { one in VStack { Image(systemName: one.symbol).font(.title3); Text("\(counts[one.symbol] ?? 0)").font(.headline) } }
            }
            Text("بدون حرق 🤐").font(.footnote.weight(.semibold)).opacity(0.8)
        }
        .foregroundStyle(Color(hex: 0xF3D9A0))
        .padding(24)
        .background(RadialGradient(colors: [Color(hex: 0x5C0F1A), Color(hex: 0x12060A)], center: .center, startRadius: 10, endRadius: 260), in: .rect(cornerRadius: 30))
        card = pictureFile(art, name: "\(show) \(episode)", width: 330)
        started = 0
        episode += 1
    }
}

/// Picks the time of the next episode; the island and the lock screen count down to it, and a notice comes ten minutes before.
private struct NextEpisode: View {
    @Environment(\.dismiss) private var dismiss
    var show: String
    var episode: Int
    @Binding var at: Double
    @State private var when = Date.now.addingTimeInterval(3600)

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("متى تبدأ؟", selection: $when, in: Date.now..., displayedComponents: [.date, .hourAndMinute])
                Section { PriorityCard(title: "\(show)، الحلقة \(episode)", detail: "تبدأ بعد شوي، جهز الفشار 🍿", face: Pose.happy.file, until: when, tag: "قبل الحلقة").listRowBackground(Color.black) }
                    footer: { Text("يطلع على شاشة القفل والجزيرة إذا كان باقي أقل من ثمان ساعات، وتنبيه قبلها بعشر دقايق.") }
            }
            .navigationTitle("نبهني قبل الحلقة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("تم", systemImage: "checkmark") { save() } }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { if at > Date.now.timeIntervalSince1970 { when = Date(timeIntervalSince1970: at) } }
    }

    private func save() {
        at = when.timeIntervalSince1970
        IslandControl.notify("episode", title: "\(show) بعد عشر دقايق 🍿", body: "الحلقة \(episode)، جهز نفسك", at: when.addingTimeInterval(-600))
        if when.timeIntervalSinceNow < 8 * 3600 {
            IslandControl.start(.episode, colour: 0xC9A24A, IslandAttributes.ContentState(title: "\(show)، الحلقة \(episode)", detail: "جهز الفشار 🍿", until: when, face: Pose.happy.file), stale: when.addingTimeInterval(3600))
        }
        dismiss()
    }
}

/// Listens to the room only to know when it gets loud; nothing is kept or sent.
@MainActor @Observable final class Ears {
    var on = false
    var loud = false
    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var calm = -40.0
    private var last = Date.distantPast

    func start() {
        Task {
            guard await AVAudioApplication.requestRecordPermission() else { return }
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker])
            try? session.setActive(true)
            let url = URL.temporaryDirectory.appending(path: "ears.caf")
            recorder = try? AVAudioRecorder(url: url, settings: [AVFormatIDKey: kAudioFormatAppleIMA4, AVSampleRateKey: 8000, AVNumberOfChannelsKey: 1])
            recorder?.isMeteringEnabled = true
            recorder?.record()
            on = recorder != nil
            timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in Task { @MainActor in self?.listen() } }
        }
    }

    private func listen() {
        guard let recorder else { return }
        recorder.updateMeters()
        let level = Double(recorder.averagePower(forChannel: 0))
        calm = calm * 0.97 + level * 0.03                   // how loud the room usually is
        let now = level > calm + 14 && Date.now.timeIntervalSince(last) > 4     // one reaction per burst of sound
        if now { last = .now }
        if now != loud { loud = now }
    }

    func stop() {
        timer?.invalidate(); timer = nil
        recorder?.stop(); recorder?.deleteRecording(); recorder = nil
        on = false; loud = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

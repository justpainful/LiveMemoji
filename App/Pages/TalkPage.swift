import SwiftUI
import ReplayKit

/// A short video of the face copying yours, with your voice. iOS records only this app's screen,
/// so the buttons hide while it records and only the face and its background are in the video.
struct TalkView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Model.self) private var model
    @State private var back = 0
    @State private var recording = false
    @State private var started = Date.now
    @State private var video: URL?
    @State private var failed = false
    @AppStorage("talk.length") private var length = 10

    private let backs: [AnyShapeStyle] = [
        AnyShapeStyle(RadialGradient(colors: [Color(hex: 0x2A7DE8), Color(hex: 0x061A3A)], center: .center, startRadius: 20, endRadius: 520)),
        AnyShapeStyle(RadialGradient(colors: [Color(hex: 0x7A1424), Color(hex: 0x12060A)], center: .center, startRadius: 20, endRadius: 520)),
        AnyShapeStyle(Color(hex: 0xF2F2F7)),
        AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFF9F0A), Color(hex: 0xFF375F)], startPoint: .top, endPoint: .bottom)),
    ]

    var body: some View {
        ZStack {
            Rectangle().fill(backs[back]).ignoresSafeArea()
            MemojiStage().frame(height: 460).offset(y: -30)
            if !recording { controls.transition(.opacity) }
            else {
                TimelineView(.periodic(from: started, by: 0.5)) { t in
                    Color.clear.onChange(of: t.date) { if t.date.timeIntervalSince(started) >= Double(length) { stop() } }
                }
            }
        }
        .contentShape(.rect)
        .onTapGesture { if recording { stop() } }
        .animation(.snappy, value: recording)
        .onAppear { model.awake(true); if !model.following { model.toggleFollow() } }
        .onDisappear { if model.following { model.toggleFollow() } }
        .alert("ما قدرت أسجل", isPresented: $failed) { Button("تم") {} } message: { Text("اسمح بالتسجيل والمايك، وجرب مرة ثانية") }
    }

    private var controls: some View {
        VStack(spacing: 16) {
            HStack {
                Button { dismiss() } label: { Image(systemName: "chevron.down").frame(width: 44, height: 44) }.buttonStyle(.glass).buttonBorderShape(.circle)
                Spacer()
                Text("فيديو بصوتك").font(.headline)
                Spacer()
                Menu { Picker("الطول", selection: $length) { ForEach([5, 10, 15, 30], id: \.self) { Text("\($0) ثانية").tag($0) } } } label: {
                    Text("\(length)ث").font(.subheadline.weight(.semibold)).frame(width: 44, height: 44)
                }
                .buttonStyle(.glass).buttonBorderShape(.circle)
            }
            Spacer()
            Text("تكلم وحرك وجهك، وهو يقلدك بصوتك").font(.subheadline.weight(.semibold)).padding(.horizontal, 14).padding(.vertical, 9).glassEffect()
            HStack(spacing: 14) {
                ForEach(backs.indices, id: \.self) { i in
                    Circle().fill(backs[i]).frame(width: 34, height: 34).overlay(Circle().strokeBorder(.white.opacity(0.35)))
                        .padding(4).overlay(Circle().strokeBorder(.white, lineWidth: back == i ? 2.5 : 0))
                        .onTapGesture { withAnimation(.snappy) { back = i } }
                }
            }
            HStack(spacing: 40) {
                if let video { ShareLink(item: video) { Image(systemName: "square.and.arrow.up").font(.title3).frame(width: 56, height: 56) }.buttonStyle(.glass).buttonBorderShape(.circle) }
                Button { start() } label: {
                    Circle().fill(.red).frame(width: 64, height: 64).padding(6).overlay(Circle().strokeBorder(.white, lineWidth: 4))
                }
                .accessibilityLabel("سجل")
            }
            .frame(height: 80)
        }
        .padding(.horizontal, 20).padding(.bottom, 20)
    }

    private func start() {
        let recorder = RPScreenRecorder.shared()
        recorder.isMicrophoneEnabled = true
        video = nil
        recorder.startRecording { error in
            Task { @MainActor in
                if error != nil { failed = true; return }
                started = .now
                recording = true
            }
        }
    }

    private func stop() {
        guard recording else { return }
        recording = false
        let url = URL.temporaryDirectory.appending(path: "Alike \(Int(Date.now.timeIntervalSince1970)).mp4")
        RPScreenRecorder.shared().stopRecording(withOutput: url) { error in
            Task { @MainActor in if error == nil { video = url } else { failed = true } }
        }
    }
}

import SwiftUI

struct HomeView: View {
    @State private var model = Model()
    @State private var showReport = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Spacer(minLength: 0)
                stage
                Text(model.line)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .contentTransition(.opacity)
                Spacer(minLength: 0)
                if !model.reactions.isEmpty { reactions }
                controls
            }
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { backdrop }
            .navigationTitle("ميموجي")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("المزيد", systemImage: "ellipsis") {
                        Button("جرب من بطاقتي", systemImage: "person.crop.circle") { model.fromCard() }
                        if model.source == .stopped { Button("جرب مرة ثانية", systemImage: "arrow.clockwise") { model.retry() } }
                        Button("تقرير التجربة", systemImage: "doc.text") { showReport = true }
                    }
                }
            }
            .sheet(isPresented: $showReport) { ReportView() }
        }
        .animation(.snappy, value: model.source)
        .task {
            model.start()
            if CommandLine.arguments.contains("-editor") { model.openEditor() }
            if CommandLine.arguments.contains("-react"), let first = model.reactions.first {
                try? await Task.sleep(for: .seconds(12))
                Engine.shared.react(first)
            }
        }
    }

    private var stage: some View {
        Group {
            if model.source == .broken || model.source == .stopped {
                Image(systemName: "face.dashed").font(.system(size: 120, weight: .thin)).foregroundStyle(.secondary)
            } else if !model.reactions.isEmpty || Engine.shared.ready {
                MemojiStage()
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .contentShape(.rect)
        .onTapGesture { if let any = model.reactions.randomElement() { Engine.shared.react(any) } }
        .accessibilityLabel("ميموجيك")
    }

    private var reactions: some View {
        ScrollView(.horizontal) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(model.reactions, id: \.self) { name in
                        Button(Engine.shared.title(forReaction: name)) { Engine.shared.react(name) }
                            .buttonStyle(.glass)
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .disabled(model.following)
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                Button { model.openEditor() } label: {
                    Label(model.source == .made ? "عدل وجهي" : "سو وجهي", systemImage: "face.smiling")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)

                Button { model.toggleFollow() } label: {
                    Label(model.following ? "وقف" : "قلدني", systemImage: model.following ? "stop.fill" : "faceid")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)

                if model.mine.count > 1 {
                    Button("التالي", systemImage: "arrow.trianglehead.2.clockwise") { model.next() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.glass)
                }
            }
            .controlSize(.extraLarge)
        }
        .padding(.horizontal, 20)
        .disabled(model.source == .broken || model.source == .stopped)
    }

    private var backdrop: some View {
        LinearGradient(colors: [Color(.systemBackground), Color.accentColor.opacity(0.22)], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

/// What worked and what did not, for sending back. Holds counts and names of calls, no Memoji data.
struct ReportView: View {
    @Environment(\.dismiss) private var dismiss
    private let text = Engine.shared.report

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(text)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .environment(\.layoutDirection, .leftToRight)
            .navigationTitle("تقرير التجربة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("تم", systemImage: "checkmark") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { ShareLink(item: text) }
            }
        }
    }
}

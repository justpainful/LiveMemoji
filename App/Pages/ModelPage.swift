import SwiftUI

/// Makes the Memoji's 3D file and hands it over.
struct ModelView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var file: URL?
    @State private var size = ""
    @State private var failed = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                FaceImage(name: Pose.happy.file).frame(width: 150, height: 150)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "rotate.3d").font(.title2.weight(.semibold)).padding(10).glassEffect(in: .circle)
                    }
                if file != nil {
                    Text("المجسم جاهز").font(.title2.bold())
                    Text("أرسله لكمبيوترك وافتحه في بلندر أو ويندوز. حركات الوجه داخله تحت Shape Keys.\n\(size)")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                } else if failed {
                    Text("ما طلع المجسم").font(.title2.bold())
                    Text("أرسل لي التقرير من المزيد وأصلحه").foregroundStyle(.secondary)
                } else {
                    ProgressView().controlSize(.large)
                    Text("أجهز المجسم").font(.title2.bold())
                    Text("خل التطبيق مفتوح، ياخذ له شوي").foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 28).padding(.top, 8)
            .frame(maxWidth: .infinity)
            .safeAreaInset(edge: .bottom) {
                Group {
                    if let file { ShareLink(item: file) { Label("أرسل المجسم", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(.glassProminent) }
                    else if failed { Button { make() } label: { Label("جرب مرة ثانية", systemImage: "arrow.clockwise").frame(maxWidth: .infinity) }.buttonStyle(.glassProminent) }
                }
                .controlSize(.extraLarge).font(.headline).padding(.horizontal, 20).padding(.bottom, 14)
            }
            .animation(.snappy, value: file)
            .navigationTitle("مجسم للكمبيوتر")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق", systemImage: "xmark") { dismiss() } } }
        }
        .presentationDetents([.medium])
        .task { if file == nil { make() } }
    }

    private func make() {
        failed = false
        Model3D.make(from: Engine.shared.recipe, note: { Engine.shared.note($0) }) { data in
            guard let data else { failed = true; return }
            #if DEBUG
            try? data.write(to: .documentsDirectory.appending(path: "model.glb"))
            #endif
            let url = URL.temporaryDirectory.appending(path: "Memoji.glb")
            guard (try? data.write(to: url, options: .atomic)) != nil else { failed = true; return }
            size = data.count.formatted(.byteCount(style: .file))
            file = url
        }
    }
}

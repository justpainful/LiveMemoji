import SwiftUI

/// Every character, each with its own name. One of them is the owner's face, in the app and the widgets.
struct OwnFacesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Model.self) private var model

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    ForEach(model.faces) { one in
                        Menu {
                            Button("غير الاسم", systemImage: "character.cursor.ibeam") { model.askName(one.id) }
                            Button("عدل الشكل", systemImage: "pencil") { model.openEditor(.one(one.id)) }
                            if one.id != model.current {
                                Button("خله وجهي", systemImage: "checkmark.circle") { model.use(one) }
                                Button("احذفه", systemImage: "trash", role: .destructive) { model.remove(one) }
                            }
                        } label: {
                            VStack(spacing: 8) { cell(one); Text(model.title(one)).font(.headline).lineLimit(1) }.foregroundStyle(Color.primary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(model.title(one) + (one.id == model.current ? "، وجهك" : ""))
                    }
                    Button { model.openEditor(.new) } label: {
                        VStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 28).fill(Color.accentColor).aspectRatio(1, contentMode: .fit)
                                .overlay { Image(systemName: "plus").font(.largeTitle.weight(.semibold)).foregroundStyle(.white) }
                            Text("شخصية جديدة").font(.headline)
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                Text(Faces.shared.busy ? "أرسم وجهك للودجت، ثواني" : "وجهك هو اللي يطلع في التطبيق والودجت. والباقي كل واحد لحاله، سمه زي ما تبي.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
            }
            .animation(.snappy, value: model.current)
            .animation(.snappy, value: model.faces)
            .navigationTitle("شخصياتي")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق", systemImage: "xmark") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func cell(_ one: OwnFace) -> some View {
        RoundedRectangle(cornerRadius: 28).fill(Color.sky).aspectRatio(1, contentMode: .fit)
            .overlay {
                if let picture = one.picture.flatMap(UIImage.init(data:)) { Image(uiImage: picture).resizable().scaledToFit().padding(18) }
                else { ProgressView() }
            }
            .overlay { if one.id == model.current { RoundedRectangle(cornerRadius: 28).strokeBorder(Color.accentColor, lineWidth: 4) } }
            .overlay(alignment: .topLeading) {
                if one.id == model.current { Text("وجهي").font(.caption.weight(.bold)).foregroundStyle(.white).padding(.horizontal, 11).padding(.vertical, 6).background(Color.accentColor, in: .capsule).padding(12) }
            }
            .contentShape(.rect(cornerRadius: 28))
    }
}

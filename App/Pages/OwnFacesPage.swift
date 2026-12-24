import SwiftUI

/// Every character, each with its own name and outfits. One of them is the owner's face, in the app and the widgets.
struct OwnFacesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Model.self) private var model
    @State private var path: [UUID] = []
    /// Shown as one of the tabs, not as a sheet over the face.
    var inTab = false
    @State private var outfits = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                FaceGrid {
                    ForEach(model.characters) { one in
                        let looks = model.looks(of: one.id), mine = model.isMine(one)
                        let shown = looks.first { $0.id == model.current } ?? one
                        NavigationLink(value: one.id) {
                            FaceCell(one: shown, badge: mine ? "وجهي" : nil, title: model.title(one), more: looks.count > 1 ? "\(looks.count) إطلالات" : nil)
                        }
                        .buttonStyle(.plain)
                        .contextMenu { CharacterActions(one: one) }
                    }
                    Button { model.openEditor(.new) } label: { PlusCell(title: "شخصية جديدة") }.buttonStyle(.plain)
                }
                Text(Faces.shared.busy ? "أرسم وجهك للودجت، ثواني" : "وجهك هو اللي يطلع في التطبيق والودجت. والباقي كل واحد لحاله، سمه زي ما تبي.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
            }
            .animation(.snappy, value: model.current)
            .animation(.snappy, value: model.faces)
            .navigationTitle("شخصياتي")
            .navigationBarTitleDisplayMode(inTab ? .large : .inline)
            .toolbar {
                if !inTab { ToolbarItem(placement: .cancellationAction) { Button("إغلاق", systemImage: "xmark") { dismiss() } } }
                ToolbarItem(placement: .primaryAction) { Button("أطقم جاهزة", systemImage: "tshirt.fill") { outfits = true } }
            }
            .sheet(isPresented: $outfits) { OutfitsView() }
            .task { if inTab, CommandLine.arguments.contains("-outfits") { try? await Task.sleep(for: .seconds(4)); outfits = true } }
            .navigationDestination(for: UUID.self) { CharacterView(id: $0) }
        }
        .presentationDetents([.large])
        .onChange(of: model.faces) { if let id = path.last, !model.faces.contains(where: { $0.id == id }) { path = [] } }
        #if DEBUG
        .task { if CommandLine.arguments.contains("-looks") { try? await Task.sleep(for: .seconds(5)); if let first = model.characters.first { path = [first.id] } } }
        #endif
    }
}

/// One character and everything it wears.
struct CharacterView: View {
    @Environment(Model.self) private var model
    var id: UUID

    var body: some View {
        ScrollView {
            FaceGrid {
                ForEach(model.looks(of: id)) { one in
                    Menu {
                        if one.id != model.current { Button(model.isMine(one) ? "البسها" : "خلها وجهي", systemImage: "checkmark.circle") { model.use(one) } }
                        Button("عدلها", systemImage: "pencil") { model.openEditor(.one(one.id)) }
                        Button("إطلالة جديدة منها", systemImage: "plus") { model.openEditor(.look(of: one.id)) }
                        if one.parent != nil {
                            Button("غير الاسم", systemImage: "character.cursor.ibeam") { model.askName(one.id) }
                            if one.id != model.current { Button("احذفها", systemImage: "trash", role: .destructive) { model.remove(one) } }
                        }
                    } label: { FaceCell(one: one, badge: one.id == model.current ? "لابسها" : nil, title: model.lookTitle(one)) }
                        .buttonStyle(.plain)
                }
                Button { model.openEditor(.look(of: id)) } label: { PlusCell(title: "إطلالة جديدة") }.buttonStyle(.plain)
            }
            Text("الإطلالة الجديدة تبدأ بنفس الوجه، وتغير فيها اللي تبي. الباقي ما يتغير.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
        }
        .animation(.snappy, value: model.current)
        .animation(.snappy, value: model.faces)
        .navigationTitle(model.faces.first { $0.id == id }.map(model.title) ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let one = model.faces.first(where: { $0.id == id }) {
                ToolbarItem(placement: .topBarTrailing) { Menu("المزيد", systemImage: "ellipsis") { CharacterActions(one: one) } }
            }
        }
    }
}

private struct CharacterActions: View {
    @Environment(Model.self) private var model
    var one: OwnFace
    var body: some View {
        Button("غير الاسم", systemImage: "character.cursor.ibeam") { model.askName(one.id) }
        Button("نسخة مستقلة", systemImage: "plus.square.on.square") { model.copy(one) }
        if !model.isMine(one) {
            Button("خله وجهي", systemImage: "checkmark.circle") { model.use(one) }
            Button("احذفه", systemImage: "trash", role: .destructive) { model.remove(one) }
        }
    }
}

private struct FaceGrid<Inside: View>: View {
    @ViewBuilder var inside: Inside
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 20) { inside }.padding(.horizontal, 20).padding(.top, 8)
    }
}

private struct FaceCell: View {
    var one: OwnFace
    var badge: String?
    var title: String
    var more: String?

    var body: some View {
        VStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 28).fill(Color.sky).aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let picture = one.picture.flatMap(UIImage.init(data:)) { Image(uiImage: picture).resizable().scaledToFit().padding(18) }
                    else { ProgressView() }
                }
                .overlay { if badge != nil { RoundedRectangle(cornerRadius: 28).strokeBorder(Color.accentColor, lineWidth: 4) } }
                .overlay(alignment: .topLeading) {
                    if let badge { Text(badge).font(.caption.weight(.bold)).foregroundStyle(.white).padding(.horizontal, 11).padding(.vertical, 6).background(Color.accentColor, in: .capsule).padding(12) }
                }
            VStack(spacing: 2) {
                Text(title).font(.headline).lineLimit(1)
                if let more { Text(more).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .foregroundStyle(Color.primary)
        .frame(maxHeight: .infinity, alignment: .top)
        .contentShape(.rect)
    }
}

private struct PlusCell: View {
    var title: String
    var body: some View {
        VStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 28).fill(Color.accentColor).aspectRatio(1, contentMode: .fit)
                .overlay { Image(systemName: "plus").font(.largeTitle.weight(.semibold)).foregroundStyle(.white) }
            Text(title).font(.headline).foregroundStyle(Color.primary)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

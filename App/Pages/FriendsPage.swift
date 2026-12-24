import SwiftUI

struct FriendsPage: View {
    @Environment(Store.self) private var store
    @State private var shown: Friend?
    @State private var naming = false
    @State private var typed = ""
    @State private var importing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    ring.frame(height: 340)
                    Text(store.friends.isEmpty ? "اجمع وجوه ربعك" : "شلتك").font(.title2.bold())
                    Text("أرسل وجهك لربعك. وإذا أرسلوا لك وجيههم افتح الملف وتطلع هنا.")
                        .foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 32)
                }
                .padding(.top, 8)
            }
            .safeAreaInset(edge: .bottom) {
                Group {
                    if store.life.name.isEmpty {
                        Button { naming = true } label: { send }
                    } else if let card = store.card() {
                        ShareLink(item: card) { send }
                    }
                }
                .id(Faces.shared.version)
                .buttonStyle(.glassProminent)
                .controlSize(.extraLarge)
                .font(.headline)
                .padding(.horizontal, 20).padding(.bottom, 14)
            }
            .navigationTitle("الشلة")
            .toolbar {
                if !store.life.name.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) { Button("غير اسمي", systemImage: "person.text.rectangle") { typed = store.life.name; naming = true } }
                }
            }
            .alert("وش اسمك؟", isPresented: $naming) {
                TextField("اسمك", text: $typed)
                Button("تم") { store.life.name = typed.trimmingCharacters(in: .whitespaces) }
                Button("إلغاء", role: .cancel) {}
            } message: { Text("يطلع لربعك تحت وجهك") }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.alike, .data]) { if case .success(let url) = $0 { store.open(url) } }
            .task { if CommandLine.arguments.contains("-friend") { try? await Task.sleep(for: .seconds(3)); shown = store.friends.first } }
            .sheet(item: $shown) { friend in
                VStack(spacing: 14) {
                    if let memoji = friend.memoji, !LiveFriend.stoppedBefore { LiveFriend(memoji: memoji).frame(width: 240, height: 240) } else {
                        picture(friend.picture).frame(width: 220, height: 220)
                    }
                    Text(friend.name).font(.title.bold())
                    if let mood = friend.mood { Text("كان \(mood.name) \(Day.title(Day.date(friend.day), from: .now))").foregroundStyle(.secondary) }
                    Button("شيله من الشلة", systemImage: "person.badge.minus", role: .destructive) { store.friends.removeAll { $0.id == friend.id }; shown = nil }
                        .buttonStyle(.glass).controlSize(.large).padding(.top, 8)
                }
                .padding(24)
                .presentationDetents([.medium])
            }
        }
    }

    private var send: some View { Label("أرسل وجهي", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }

    private func picture(_ data: Data) -> some View {
        Group { if let image = UIImage(data: data) { Image(uiImage: image).resizable().scaledToFit() } }
    }

    /// The owner in the middle, friends around. Six places at least, up to twelve.
    private var ring: some View {
        let friends = store.friends.prefix(12), places = max(6, friends.count)
        let size: CGFloat = places > 8 ? 56 : 68
        return ZStack {
            Face(pose: store.life.moods[Day.key(.now)]?.pose ?? .happy).padding(13).frame(width: 148, height: 148).background(Color.sky, in: .circle)
            ForEach(0..<places, id: \.self) { i in
                let angle = Double(i) / Double(places) * 2 * .pi - .pi / 2
                Group {
                    if i < friends.count {
                        let friend = friends[i]
                        Button { shown = friend } label: {
                            picture(friend.picture).padding(7).frame(width: size, height: size)
                                .background((friend.mood?.colour ?? .accentColor).opacity(0.35), in: .circle)
                                .overlay(alignment: .bottom) { Text(friend.name).font(.caption.weight(.semibold)).lineLimit(1).fixedSize().offset(y: 19) }
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button { importing = true } label: {
                            Image(systemName: "plus").font(.title3).foregroundStyle(Color.accentColor).frame(width: size, height: size)
                                .background(Color(light: 0xE9F3FF, dark: 0x1C1C1E), in: .circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("أضف وجه من ملف")
                    }
                }
                .offset(x: cos(angle) * 128, y: sin(angle) * 128)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// A friend's Memoji, alive. It is made when the page opens and gone when it closes.
struct LiveFriend: UIViewRepresentable {
    var memoji: Data
    /// The app stopped last time while drawing one: pictures only, until the next start.
    static let stoppedBefore: Bool = {
        let kept = UserDefaults.standard, was = kept.bool(forKey: "drawing.friend")
        kept.set(false, forKey: "drawing.friend")
        return was
    }()
    func makeCoordinator() -> Engine { Engine(asGuest: ()) }
    func makeUIView(context: Context) -> UIView {
        let box = UIView(), engine = context.coordinator
        engine.saving = UserDefaults.standard.bool(forKey: "saving")
        guard engine.load(), engine.show(memoji), let view = engine.view else { return box }
        view.frame = box.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        box.addSubview(view)
        return box
    }
    func updateUIView(_ box: UIView, context: Context) {}
    static func dismantleUIView(_ box: UIView, coordinator: Engine) { coordinator.close() }
}

import SwiftUI

/// "قل له": a black glass sheet that drops from the island with four things to do, picked by the time of day.
struct SayPanel: View {
    var pick: (Action) -> Void
    var close: () -> Void
    @State private var shown = false

    enum Action: String, CaseIterable, Identifiable {
        case outfit, wallpaper, morningSticker, mood, study, group, surprise, dayFilm, watch, remind, voice, sleep
        var id: Self { self }
        var title: String {
            switch self {
            case .outfit: "طقم اليوم"; case .wallpaper: "خلفية جديدة"; case .morningSticker: "ملصق صباح الخير"; case .mood: "غير مزاجي"
            case .study: "ذاكر معي"; case .group: "صورة مع الشلة"; case .surprise: "فاجئني"; case .dayFilm: "فيلم اليوم"
            case .watch: "شغل المتابعة"; case .remind: "نبهني قبل الحلقة"; case .voice: "رد فعل بصوتي"; case .sleep: "نومني"
            }
        }
        var symbol: String {
            switch self {
            case .outfit: "tshirt.fill"; case .wallpaper: "iphone"; case .morningSticker: "sun.max.fill"; case .mood: "theatermasks.fill"
            case .study: "book.fill"; case .group: "person.3.fill"; case .surprise: "dice.fill"; case .dayFilm: "film.fill"
            case .watch: "sofa.fill"; case .remind: "bell.fill"; case .voice: "waveform"; case .sleep: "moon.stars.fill"
            }
        }
        var colour: Color {
            switch self {
            case .outfit: .purple; case .wallpaper: .blue; case .morningSticker: .orange; case .mood: .pink
            case .study: .green; case .group: .orange; case .surprise: .yellow; case .dayFilm: .red
            case .watch: Color(hex: 0xFF375F); case .remind: .orange; case .voice: .blue; case .sleep: .indigo
            }
        }
    }

    /// Morning until noon, afternoon until six, then night.
    static func now(_ date: Date = .now) -> (greeting: String, actions: [Action]) {
        let hour = Day.calendar.component(.hour, from: date), day = date.formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "ar")))
        if (4..<12).contains(hour) { return ("صباح \(day)", [.outfit, .wallpaper, .morningSticker, .mood]) }
        if (12..<18).contains(hour) { return ("عصر \(day)", [.study, .group, .surprise, .dayFilm]) }
        return ("ليلة \(day)", [.watch, .remind, .voice, .sleep])
    }

    var body: some View {
        let set = Self.now()
        ZStack(alignment: .top) {
            Color.black.opacity(shown ? 0.35 : 0).ignoresSafeArea().onTapGesture { hide() }
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Face(pose: .happy).frame(width: 54, height: 54)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(set.greeting).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        Text("وش نسوي؟").font(.title2.weight(.semibold))
                    }
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                    ForEach(set.actions) { one in
                        Button { hide(); pick(one) } label: {
                            HStack(spacing: 10) {
                                Image(systemName: one.symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
                                    .frame(width: 40, height: 40).background(one.colour, in: .circle).shadow(color: one.colour.opacity(0.6), radius: 9)
                                Text(one.title).font(.subheadline.weight(.semibold)).foregroundStyle(.white).multilineTextAlignment(.leading).lineLimit(2)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 12).frame(height: 70)
                            .background(LinearGradient(colors: [.white.opacity(0.11), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 22))
                            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 64).padding(.bottom, 20)
            .background(LinearGradient(stops: [.init(color: .black, location: 0.6), .init(color: .black.opacity(0.8), location: 0.85), .init(color: .black.opacity(0.4), location: 1)], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 46))
            .overlay(RoundedRectangle(cornerRadius: 46).strokeBorder(LinearGradient(colors: [.clear, .white.opacity(0.4)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
            .shadow(color: .black.opacity(0.45), radius: 24, y: 14)
            .padding(.horizontal, 10)
            .scaleEffect(x: shown ? 1 : 0.35, y: shown ? 1 : 0.1, anchor: .top)
            .opacity(shown ? 1 : 0)
            .ignoresSafeArea(edges: .top)
            .padding(.top, 8)
            .gesture(DragGesture().onEnded { if $0.translation.height < -30 { hide() } })
        }
        .environment(\.colorScheme, .dark)
        .onAppear { withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { shown = true } }
    }

    private func hide() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { shown = false }
        Task { try? await Task.sleep(for: .milliseconds(280)); close() }
    }
}

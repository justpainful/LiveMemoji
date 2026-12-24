import SwiftUI

/// Somebody who can be in the picture: one of the owner's Memoji, or a friend who sent theirs.
struct Somebody: Identifiable, Equatable {
    var id: String
    var name: String
    var recipe: Data?
    var picture: UIImage?
    /// The character this is an outfit of, and what the outfit is called.
    var group = ""
    var look = ""
}

struct SelfieShape: Identifiable, Equatable {
    var name: String
    var symbol: String
    var w: CGFloat
    var h: CGFloat
    var id: String { name }
    static let all = [
        SelfieShape(name: "صورة", symbol: "rectangle.portrait", w: 2250, h: 3000),
        SelfieShape(name: "مربع", symbol: "square", w: 2400, h: 2400),
        SelfieShape(name: "ستوري", symbol: "iphone", w: 1800, h: 3200),
    ]
}

/// One place in the picture: who stands there and what they do.
struct Seat: Equatable {
    var who = ""
    var move = ""
    var flipped = false
    var nudge = CGSize.zero             // parts of the picture
    var key: String { who + "|" + move }
}

struct SelfieLook: Equatable {
    var near = 0.55                     // 0 apart, 1 cheek to cheek
    var lean = 6.0
    var size = 1.0
    var card = false                    // an instant photo, with a white edge to write on
    var words = ""
}

/// The selfie itself. The first one holds the phone: on the left, nearer and bigger. All of it is in parts of the picture.
struct SelfieArt: View {
    var look: SelfieLook
    var light: AvatarLook
    var seats: [Seat]
    var faces: [Cut?]
    var photo: UIImage?
    var width: CGFloat
    var height: CGFloat

    var body: some View {
        Group {
            if look.card {
                let edge: CGFloat = width * 0.055, foot: CGFloat = height * 0.16
                VStack(spacing: 0) {
                    scene(width - edge * 2, height - edge - foot)
                    Text(look.words).font(.system(size: foot * 0.36, weight: .bold, design: .rounded)).foregroundStyle(Color(hex: 0x2A2A2E))
                        .lineLimit(1).minimumScaleFactor(0.3).frame(width: width - edge * 2, height: foot)
                }
                .padding(.top, edge)
                .frame(width: width, height: height)
                .background(Color(hex: 0xFBFBF9))
            } else { scene(width, height) }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func scene(_ w: CGFloat, _ h: CGFloat) -> some View {
        ZStack {
            LitBack(look: light, photo: photo, size: CGSize(width: w, height: h))
            person(1, w, h)
            person(0, w, h)
        }
        .frame(width: w, height: h)
        .clipped()
    }

    @ViewBuilder private func person(_ i: Int, _ w: CGFloat, _ h: CGFloat) -> some View {
        if i < faces.count, let face = faces[i] {
            let p = Place(face, i, seats[i], look, w, h)
            LitFace(look: light, image: p.mirrored ? face.image.withHorizontallyFlippedOrientation() : face.image, big: p.big, unit: h * 0.6)
                .rotationEffect(.degrees(p.turn), anchor: face.bust ? .bottom : .center)
                .position(x: p.x, y: p.y)
        }
    }

    /// Where one of them stands. The heads are what is lined up, because an arm makes the picture wider on one side.
    struct Place {
        var big: CGFloat, x: CGFloat, y: CGFloat, turn: Double, mirrored: Bool

        init(_ face: Cut, _ i: Int, _ seat: Seat, _ look: SelfieLook, _ w: CGFloat, _ h: CGFloat) {
            let side: CGFloat = i == 0 ? -1 : 1
            // an arm goes to the outside, where there is room for it
            let armInside = face.head * side > 0.05
            mirrored = armInside != seat.flipped
            let head: CGFloat = mirrored ? -face.head : face.head
            let base: CGFloat = min(h * 0.74, w * 0.86) * CGFloat(look.size)
            let chest: CGFloat = base * (i == 0 ? 1.04 : 0.95)
            big = face.bust ? chest : chest * 0.64                       // with a chest, the head is about two thirds
            turn = Double(-side) * look.lean
            let tilt: CGFloat = CGFloat(look.lean) * .pi / 180
            let apart: CGFloat = base * (0.66 - 0.24 * CGFloat(look.near)) / 2
            let swing: CGFloat = face.bust ? big * 0.62 * sin(tilt) : 0      // leaning moves the head to the middle
            x = w / 2 + side * (apart + swing) - head * big + seat.nudge.width * w
            if face.bust {
                let sink: CGFloat = sin(abs(tilt)) * face.wide * big / 2     // no corner of the chest leaves the lower edge
                y = h - big / 2 + face.gap * big + sink + 1 + max(0, seat.nudge.height) * h
            } else {
                y = h - chest * 0.62 + seat.nudge.height * h
            }
        }
    }
}

/// Two Memoji next to each other in one picture, as if they took it themselves.
struct SelfieView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Model.self) private var model
    @Environment(Store.self) private var store
    @State private var shape = SelfieShape.all[0]
    @State private var look = SelfieLook()
    @State private var light = AvatarLook()
    @State private var seats = [Seat(), Seat()]
    @State private var at = 0
    @State private var people: [Somebody] = []
    @State private var faces: [String: Cut] = [:]
    @State private var photo: UIImage?
    @State private var from: (seat: Int, was: CGSize)?
    @State private var flash = 0.0
    @State private var shots = 0
    @State private var saving = false
    @State private var said: String?
    @State private var file: URL?

    /// The moves with a chest and a hand look best in a selfie.
    private static let best = ["victory_hand", "callMe", "thumbs_up", "finger_heart", "smirk", "person_waving", "happy_person_raising_one_hand", "hugging_face", "fist_bump", "peekaboo"]
    private var moves: [String] { Self.best.filter(model.reactions.contains) + model.reactions.filter { !Self.best.contains($0) } }
    private var cuts: [Cut?] { seats.map { faces[$0.key] } }
    private var ready: Bool { !cuts.contains { $0 == nil } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                preview
                ScrollView {
                    VStack(spacing: 14) { who; stand; sizes; BackCard(look: $light, photo: $photo, clearable: false); LightCard(look: $light) }
                        .padding(.horizontal, 16).padding(.vertical, 6).padding(.bottom, 24)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("سيلفي")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق", systemImage: "xmark") { dismiss() } }
                if let file { ToolbarItem(placement: .confirmationAction) { ShareLink(item: file) { Label("أرسلها", systemImage: "square.and.arrow.up") } } }
            }
            .alert(said ?? "", isPresented: .init(get: { said != nil }, set: { if !$0 { said = nil } })) { Button("تم") {} }
        }
        .task {
            gather()
            light.back = AvatarLook.backs[5]
            let me = people.first { $0.id == model.current?.uuidString } ?? people[0]
            seats[0] = Seat(who: me.id, move: moves.first ?? "")
            seats[1] = Seat(who: (people.first { $0.group != me.group } ?? me).id, move: moves.dropFirst().first ?? moves.first ?? "")
            #if DEBUG
            tryLook()
            #endif
            await load()
            #if DEBUG
            if CommandLine.arguments.contains("-try-selfie") { await keepTry() }
            #endif
        }
        .onChange(of: seats.map(\.key)) { Task { await load() } }
        .onChange(of: model.faces) { was, now in
            gather()
            if now.count > was.count, let new = now.last { seats[at].who = new.id.uuidString }     // made from here: it takes the place that was picked
            else { faces = [:]; Task { await load() } }                                            // changed: drawn again
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: shots)
    }

    // MARK: The picture and the shutter

    private var preview: some View {
        VStack(spacing: 12) {
            GeometryReader { box in
                SelfieArt(look: look, light: light, seats: seats, faces: cuts, photo: photo, width: box.size.width, height: box.size.height)
                    .overlay { if !ready { ProgressView().controlSize(.large).tint(.white) } }
                    .overlay { Color.white.opacity(flash) }
                    .clipShape(.rect(cornerRadius: look.card ? 6 : 26, style: .continuous))
                    .shadow(color: .black.opacity(0.2), radius: 18, y: 8)
                    .gesture(DragGesture(minimumDistance: 2)
                        .onChanged { drag in
                            let now = from ?? { let i = drag.startLocation.x < box.size.width / 2 ? 0 : 1; return (i, seats[i].nudge) }()
                            from = now
                            seats[now.seat].nudge = CGSize(width: now.was.width + drag.translation.width / box.size.width, height: now.was.height + drag.translation.height / box.size.height)
                        }
                        .onEnded { _ in from = nil })
            }
            .aspectRatio(shape.w / shape.h, contentMode: .fit)
            .frame(maxHeight: 330)
            .environment(\.layoutDirection, .leftToRight)
            HStack(spacing: 34) {
                Button { trade() } label: { Image(systemName: "arrow.left.arrow.right").frame(width: 30, height: 34) }
                    .buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel("بدل الأماكن")
                Button { Task { await shoot() } } label: {
                    Circle().fill(.white).padding(6).overlay { Circle().strokeBorder(Color(.systemGray2), lineWidth: 3) }
                        .overlay { if saving { ProgressView().tint(.gray) } }.frame(width: 66, height: 66)
                }
                .buttonStyle(.plain).disabled(!ready || saving).accessibilityLabel("صور")
                Button { seats[at].flipped.toggle() } label: { Image(systemName: "arrow.trianglehead.left.and.right.righttriangle.left.righttriangle.right").frame(width: 30, height: 34) }
                    .buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel("اقلب الشخصية")
            }
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 10)
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: shape)
        .animation(.snappy, value: look.card)
    }

    // MARK: The choices

    private var who: some View {
        ArtCard("الشخصيات", "person.2.fill") {
            HStack(spacing: 10) { chip(0, "اللي يصور"); chip(1, "اللي معه") }.environment(\.layoutDirection, .leftToRight)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(people.filter { $0.group == $0.id }) { one in
                        round(one, one.name, picked: somebody(at)?.group == one.id)
                    }
                    Button { model.openEditor(.new) } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "plus").font(.title2.weight(.semibold)).foregroundStyle(.white).frame(width: 64, height: 64).background(Color.accentColor, in: .circle)
                            Text("جديدة").font(.caption.weight(.semibold))
                        }
                    }
                    .buttonStyle(.plain).accessibilityLabel("شخصية جديدة")
                }
                .padding(.horizontal, 16)
            }
            .padding(.horizontal, -16)
            let looks = people.filter { $0.group == somebody(at)?.group }
            if looks.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) { ForEach(looks) { one in round(one, one.look, picked: seats[at].who == one.id) } }.padding(.horizontal, 16)
                }
                .padding(.horizontal, -16)
            }
            if people.count < 2 {
                Text("سو شخصية ثانية بالاسم اللي تبي، أو خل صديقك يرسل وجهه من الشلة").font(.footnote).foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(moves, id: \.self) { name in
                        Button { seats[at].move = name } label: {
                            SomebodyThumb(name: name, recipe: somebody(at)?.recipe).frame(width: 80, height: 80).background(Color.sky, in: .rect(cornerRadius: 20))
                                .overlay { if seats[at].move == name { RoundedRectangle(cornerRadius: 20).strokeBorder(Color.accentColor, lineWidth: 3) } }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Engine.shared.title(forReaction: name))
                    }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 84).padding(.horizontal, -16)
            .id(seats[at].who)
        }
    }

    private func round(_ one: Somebody, _ title: String, picked: Bool) -> some View {
        Button { seats[at].who = one.id } label: {
            VStack(spacing: 6) {
                Group { if let picture = one.picture { Image(uiImage: picture).resizable().scaledToFit().padding(7) } else { Image(systemName: "face.smiling").font(.title) } }
                    .frame(width: 64, height: 64).background(Color.sky, in: .circle)
                    .overlay { if picked { Circle().strokeBorder(Color.accentColor, lineWidth: 3) } }
                Text(title).font(.caption.weight(.semibold)).lineLimit(1).frame(maxWidth: 74)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    private func chip(_ i: Int, _ title: String) -> some View {
        Button { at = i } label: {
            HStack(spacing: 8) {
                if let picture = somebody(i)?.picture { Image(uiImage: picture).resizable().scaledToFit().frame(width: 32, height: 32) }
                Text(title).font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity).frame(height: 50)
            .foregroundStyle(at == i ? Color.white : Color.primary)
            .background(at == i ? Color.accentColor : Color(.tertiarySystemFill), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(at == i ? .isSelected : [])
    }

    private var stand: some View {
        ArtCard("الوقفة", "figure.2") {
            ArtSlider("القرب", "arrow.right.and.line.vertical.and.arrow.left", $look.near, 0...1.4)
            ArtSlider("الميلان", "rotate.right", $look.lean, -4...16)
            ArtSlider("الحجم", "arrow.up.left.and.arrow.down.right", $look.size, 0.7...1.4)
            Text("واسحب كل واحد في الصورة وين ما تبي").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var sizes: some View {
        ArtCard("الصورة", "crop") {
            HStack(spacing: 8) {
                ForEach(SelfieShape.all) { one in
                    Button { shape = one } label: {
                        VStack(spacing: 6) { Image(systemName: one.symbol).font(.title3); Text(one.name).font(.caption.weight(.semibold)) }
                            .frame(maxWidth: .infinity).frame(height: 62)
                            .foregroundStyle(shape == one ? Color.white : Color.primary)
                            .background(shape == one ? Color.accentColor : Color(.tertiarySystemFill), in: .rect(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
            }
            Toggle(isOn: $look.card) { Label("إطار صورة فورية", systemImage: "photo.artframe") }
            if look.card {
                TextField("اكتب تحت الصورة", text: $look.words).textFieldStyle(.plain).padding(.horizontal, 14).frame(height: 46)
                    .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 14))
            }
        }
    }

    // MARK: Work

    private func somebody(_ i: Int) -> Somebody? { people.first { $0.id == seats[i].who } }

    /// The owner's own first, with the one in use at the front, then the friends who sent a living face.
    private func gather() {
        var all: [Somebody] = []
        for whole in model.characters {
            for one in model.looks(of: whole.id) {
                all.append(Somebody(id: one.id.uuidString, name: model.title(whole), recipe: one.data, picture: one.picture.flatMap(UIImage.init(data:)), group: whole.id.uuidString, look: model.lookTitle(one)))
            }
        }
        let plain = Shared.load(Pose.happy.file).flatMap(UIImage.init(data:))
        if all.isEmpty { for (i, one) in model.mine.enumerated() { all.append(Somebody(id: "own\(i)", name: i == 0 ? "أنا" : "شخصية \(i + 1)", recipe: one, picture: i == model.index ? plain : nil)) } }
        if all.isEmpty { all.append(Somebody(id: "sample", name: "وجه تجربة", recipe: nil, picture: plain)) }
        for one in store.friends { if let recipe = one.memoji { all.append(Somebody(id: one.id.uuidString, name: one.name, recipe: recipe, picture: UIImage(data: one.picture))) } }
        for i in all.indices where all[i].group.isEmpty { all[i].group = all[i].id }
        people = all
    }

    private func trade() {
        withAnimation(.snappy) {
            seats.swapAt(0, 1)
            for i in 0...1 { seats[i].nudge = .zero }
            at = 1 - at
        }
    }

    private func load() async {
        for i in 0...1 {
            let key = seats[i].key, name = seats[i].move
            guard faces[key] == nil, let one = somebody(i) else { continue }
            if let picture = await Faces.shared.move(name, of: one.recipe) { faces[key] = Cut(picture) }
        }
    }

    /// The same picture with both drawn again at the size they have in the file.
    private func render() async -> Data? {
        var sharp: [Cut?] = []
        for i in 0...1 {
            if let one = somebody(i), let big = await Faces.shared.big(seats[i].move, of: one.recipe) { sharp.append(Cut(big)) }
            else { sharp.append(faces[seats[i].key]) }
        }
        let art = ImageRenderer(content: SelfieArt(look: look, light: light, seats: seats, faces: sharp, photo: photo, width: shape.w / 2, height: shape.h / 2))
        art.scale = 2
        art.isOpaque = true
        return art.uiImage?.jpegData(compressionQuality: 0.95)
    }

    private func shoot() async {
        saving = true
        defer { saving = false }
        shots += 1
        flash = 1
        withAnimation(.easeOut(duration: 0.55)) { flash = 0 }
        guard let data = await render() else { said = "ما قدرت أرسم الصورة"; return }
        let url = URL.temporaryDirectory.appending(path: "Alike-selfie.jpg")
        try? data.write(to: url, options: .atomic)
        file = url
        said = await Gallery.keep(data)
    }

    #if DEBUG
    /// The simulator run looks at each shape, and at the full size file.
    private func tryLook() {
        guard let i = CommandLine.arguments.firstIndex(of: "-try-selfie"), let n = Int(CommandLine.arguments[i + 1]) else { return }
        shape = SelfieShape.all[n % 3]
        light.back = AvatarLook.backs[[5, 1, 11][n % 3]]
        light.light = [.soft, .studio, .night][n % 3]
        if n == 1 { look.card = true; look.words = "أحلى صورة"; at = 1 }
    }
    private func keepTry() async {
        let n = CommandLine.arguments[CommandLine.arguments.firstIndex(of: "-try-selfie")! + 1]
        try? await render()?.write(to: URL.documentsDirectory.appending(path: "selfie-\(n).jpg"))
    }
    #endif
}

/// One move of this Memoji, which may not be the one in use.
private struct SomebodyThumb: View {
    var name: String
    var recipe: Data?
    @State private var image: UIImage?
    var body: some View {
        Group { if let image { Image(uiImage: image).resizable().scaledToFit().padding(7) } else { ProgressView() } }
            .task { image = await Faces.shared.move(name, of: recipe) }
    }
}

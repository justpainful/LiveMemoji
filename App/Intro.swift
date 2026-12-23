import SwiftUI

/// The Alike mark, drawn at one moment. A ring of three equal parts turns in depth, opens into two eyes and a smile,
/// and winks. The same shapes and colours as the approved logo film.
struct Mark {
    /// Where the mark is: 0 is the ring, 1 the face.
    var face = 1.0
    var grow = 1.0, draw = 1.0
    var spin = 0.0, tilt = 0.0, roll = 0.0
    var wink = 0.0, grin = 0.0
    var time = 2.33

    static let still = Mark()

    /// - Parameter returning: the app was open before: the still face goes back into the ring instead of growing from a dot.
    static func at(_ t: Double, returning: Bool) -> Mark {
        var m = Mark()
        let began = returning ? Intro.late : 0
        m.time = t
        m.grow = returning ? 1 : seg(t, 0, 0.32)
        m.draw = returning ? 1 : seg(t, 0.06, 0.5)
        m.face = settle((t - 1.2) / 0.62)
        if returning { m.face = max(m.face, 1 - seg(t, began, began + 0.34)) }
        m.spin = 2 * .pi * seg(t, began, 1.4)
        let turning = min(max((t - began) / (1.4 - began), 0), 1)
        m.tilt = sin(turning * 2 * .pi) * 52 * .pi / 180 * (1 - seg(t, 1.1, 1.4)) * seg(t, began, began + 0.3)
        m.wink = bump(t, 2.02, 2.14, 2.26, 2.4)
        m.grin = bump(t, 1.98, 2.16, 2.4, 2.62)
        m.roll = -6 * .pi / 180 * m.grin
        return m
    }

    func paint(in context: GraphicsContext, size: CGSize) {
        let q = min(size.width, size.height) / 1024
        let e = min(1.06, max(0, face)), n = 48
        let a = spin + roll, ca = cos(a), sa = sin(a), ct = cos(tilt), st = sin(tilt)

        func place(_ p: CGPoint, bulge: Double) -> (CGPoint, Double) {
            var x = p.x, y = p.y, z = bulge * (1 - (x * x + y * y) / (330 * 330))
            let flat = (1500 - z) / 1500          // facing front it is exactly the flat mark
            x *= flat; y *= flat
            (x, y) = (x * ca - y * sa, x * sa + y * ca)
            (y, z) = (y * ct - z * st, y * st + z * ct)
            let f = 1500 / (1500 - z)
            return (CGPoint(x: size.width / 2 + x * f * q, y: size.height / 2 + (y * f + 8) * q), f * q)
        }

        let shown = Int(Double(n) * draw)
        if shown > 1 {
            let first = (n - shown) / 2
            for part in 0..<3 {
                let shut = part == 1 ? wink : 0
                let width = (46 + 42 * min(1, e)) * (part < 2 ? 1 - 0.2 * shut * e : 1) * min(1, grow * 1.2)
                var last: CGPoint?
                for i in first..<(first + shown) {
                    let u = Double(i) / Double(n - 1) * 2 - 1
                    let r = Self.ring(part, u), f = Self.faceShape(part, u, shut: shut, grin: grin)
                    let flat = CGPoint(x: r.x * grow * (1 - e) + f.x * e, y: r.y * grow * (1 - e) + f.y * e)
                    let (p, s) = place(flat, bulge: 170 * e)
                    let c = Self.colour(atan2(flat.y, flat.x) / (2 * .pi) + time * 0.42)
                    if let last {
                        let line = Path { $0.move(to: last); $0.addLine(to: p) }
                        context.stroke(line, with: .color(c), style: .init(lineWidth: width * s, lineCap: .round))
                    }
                    last = p
                }
            }
        }
        let (d, s) = place(CGPoint(x: 0, y: 46 * e), bulge: 205 * e)
        let r = 50 * min(1, grow) * s
        context.fill(Path(ellipseIn: CGRect(x: d.x - r, y: d.y - r, width: 2 * r, height: 2 * r)), with: .color(Self.colour(time * 0.42 + 0.1)))
    }

    // MARK: Shapes

    /// `part`: 0 left eye, 1 right eye, 2 smile. `u` runs from -1 to 1 along it.
    private static func ring(_ part: Int, _ u: Double) -> CGPoint {
        let middle = [210.0, 330.0, 90.0][part] * .pi / 180
        let a = middle + u * 47 * .pi / 180 * (part == 0 ? 1 : -1)
        return CGPoint(x: cos(a) * 300, y: sin(a) * 300)
    }

    private static func faceShape(_ part: Int, _ u: Double, shut: Double, grin: Double) -> CGPoint {
        if part < 2 {
            let x = part == 0 ? -200.0 : 200.0, y = -128 + 16 * shut
            if shut <= 0.6 { return CGPoint(x: x, y: y + u * 78 * (1 - shut / 0.6)) }
            let k = (shut - 0.6) / 0.4
            return CGPoint(x: x + u * 62 * k, y: y - 20 * k * (1 - u * u) + 10 * k)
        }
        let t = (u + 1) / 2, v = 1 - t, g = grin * 28
        let a = v * v * v, b = 3 * t * v * v, c = 3 * t * t * v, d = t * t * t
        let x = a * (-200 - g * 0.6) - b * 160 + c * 160 + d * (200 + g * 0.6)
        let y = (a + d) * (128 - g) + (b + c) * (288 + g * 0.5)
        return CGPoint(x: x, y: y)
    }

    private static let stops: [(Double, Double, Double)] = [(120, 226, 255), (52, 150, 255), (92, 98, 255), (52, 150, 255), (120, 226, 255)]
    private static func colour(_ turn: Double) -> Color {
        let v = (turn - turn.rounded(.down)) * 4, i = min(3, Int(v)), k = v - Double(i), f = k * k * (3 - 2 * k)
        let a = stops[i], b = stops[i + 1]
        return Color(.sRGB, red: (a.0 + (b.0 - a.0) * f) / 255, green: (a.1 + (b.1 - a.1) * f) / 255, blue: (a.2 + (b.2 - a.2) * f) / 255)
    }

    // MARK: Timing

    static func seg(_ t: Double, _ a: Double, _ b: Double) -> Double {
        let x = min(1, max(0, (t - a) / (b - a)))
        return x * x * x * (x * (6 * x - 15) + 10)
    }
    private static func bump(_ t: Double, _ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double { seg(t, a, b) * (1 - seg(t, c, d)) }
    /// Arrives with one small swing.
    private static func settle(_ t: Double) -> Double {
        let x = min(1, max(0, t))
        return 1 - pow(1 - x, 3) * cos(x * .pi * 1.15)
    }
}

struct MarkView: View {
    var mark: Mark
    var body: some View {
        Canvas { context, size in mark.paint(in: context, size: size) }
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityHidden(true)
    }
}

/// Plays over the app each time it is opened. A touch skips it.
struct Intro: ViewModifier {
    static let late = 0.5, leave = 2.6, end = 2.95      // when a return starts, when it begins to go, when it is gone

    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var shown = true
    @State private var began: Date?
    @State private var returning = false
    @State private var away = false

    func body(content: Content) -> some View {
        ZStack {                                  // beside the page, not on it, so it always fills the screen
            content
            if shown { cover.zIndex(1) }
        }
            .statusBarHidden(shown)
            .onChange(of: phase, initial: true) { _, now in
                if now == .background {            // the still mark is what the app switcher shows
                    away = true; returning = true; began = nil; shown = true
                } else if now == .active, began == nil, shown {
                    began = .now; away = false
                }
            }
            .task(id: began) {
                guard began != nil else { return }
                let start = returning ? Self.late : 0
                if still {
                    try? await Task.sleep(for: .seconds(0.7))
                } else {
                    let tap = UIImpactFeedbackGenerator(style: .soft)
                    tap.prepare()
                    guard (try? await Task.sleep(for: .seconds(1.45 - start))) != nil else { return }
                    if shown { tap.impactOccurred() }                 // the face comes together
                    guard (try? await Task.sleep(for: .seconds(Self.leave - 1.45))) != nil else { return }
                }
                leave()
            }
    }

    private func leave() {
        guard shown, !away else { return }
        withAnimation(.easeOut(duration: Self.end - Self.leave)) { shown = false }
    }

    private var cover: some View {
        ZStack {
            Color.black
            TimelineView(.animation(paused: began == nil || still)) { line in
                let t = began.map { line.date.timeIntervalSince($0) + (returning ? Self.late : 0) }
                MarkView(mark: still ? .still : t.map { Mark.at(max(0, $0), returning: returning) } ?? (returning ? .still : Mark(grow: 0, draw: 0)))
            }
            .frame(width: 300, height: 300)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .contentShape(.rect)
        .onTapGesture { leave() }
        .accessibilityElement()
        .accessibilityLabel("Alike")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("تخطي")
        .transition(.opacity.combined(with: .scale(1.12)))
    }
}

/// Moments of the intro side by side, for checking it in the simulator with `-introsheet`.
struct IntroSheet: View {
    private let first = [0.15, 0.3, 0.5, 0.75, 1.0, 1.25, 1.4, 1.55, 1.8, 2.1, 2.2, 2.5]
    private let again = [0.5, 0.65, 0.8, 1.0, 1.2, 1.4, 1.55, 1.8, 2.2]
    var body: some View {
        VStack(spacing: 24) { grid(first, false); grid(again, true) }
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(.black).environment(\.layoutDirection, .leftToRight)
    }
    private func grid(_ times: [Double], _ returning: Bool) -> some View {
        LazyVGrid(columns: .init(repeating: .init(spacing: 2), count: 4), spacing: 2) {
            ForEach(times, id: \.self) { MarkView(mark: .at($0, returning: returning)).aspectRatio(1, contentMode: .fit) }
        }
    }
}

import AppIntents
import SwiftUI
import UIKit
import WidgetKit

/// A widget the owner made: a colour or a photo, their Memoji doing one thing, and words. Places are parts of the
/// widget, 0 to 1 from the left and the top, so one design fits every size.
struct Custom: Codable, Identifiable, Equatable {
    enum Size: Int, Codable, CaseIterable, Identifiable {
        case small, medium, large
        var id: Int { rawValue }
        var name: String { ["صغير", "وسط", "كبير"][rawValue] }
        /// Points on a current iPhone, for the preview.
        var points: CGSize { [CGSize(width: 170, height: 170), CGSize(width: 364, height: 170), CGSize(width: 364, height: 382)][rawValue] }
    }
    /// What the face does: goes with the day, one chosen move, or is not there.
    enum Who: String, Codable { case day, move, none }

    var id = UUID()
    var size = Size.medium
    var colour = 0x0A7AFF
    var photo = false
    var shade = 0.15
    var who = Who.day
    var move = ""
    var faceSize = 0.8
    var faceX = 0.78
    var faceY = 0.54
    var words = ""
    var wordsFromDay = false
    var bubble = false
    var ink = 0xFFFFFF
    var wordsSize = 22.0
    var round = false
    var wordsX = 0.32
    var wordsY = 0.5

    /// The part of the photo this size shows. A widget refuses pictures much over 700,000 dots.
    var photoFile: String { "own-\(id.uuidString)-photo" }
    var faceFile: String { "own-\(id.uuidString)-face" }
    var title: String { words.isEmpty ? (wordsFromDay ? "كلام يومي" : "ودجت بدون كلام") : words }

    static func all() -> [Custom] { Shared.load("customs.json").flatMap { try? JSONDecoder().decode([Custom].self, from: $0) } ?? [] }

    /// Good places to start from when the size changes.
    mutating func arrange() {
        switch size {
        case .small: (faceX, faceY, faceSize, wordsX, wordsY, wordsSize) = (0.5, 0.38, 0.68, 0.5, 0.85, 16)
        case .medium: (faceX, faceY, faceSize, wordsX, wordsY, wordsSize) = (0.78, 0.54, 0.86, 0.32, 0.5, 22)
        case .large: (faceX, faceY, faceSize, wordsX, wordsY, wordsSize) = (0.5, 0.58, 0.74, 0.5, 0.14, 26)
        }
    }
}

/// The background, kept apart because a widget wants it separately.
struct CustomBack: View {
    var custom: Custom
    var photo: UIImage?
    var body: some View {
        if custom.photo, let photo {
            Color.black
                .overlay { Image(uiImage: photo).resizable().scaledToFill() }
                .overlay { Color.black.opacity(custom.shade) }
                .clipped()
        } else {
            Color(hex: custom.colour)
        }
    }
}

struct CustomFront: View {
    enum Part { case face, words }
    var custom: Custom
    var face: UIImage?
    var words: String
    /// Set in the maker only: a part was dragged to a new place.
    var moved: ((Part, CGPoint) -> Void)?

    var body: some View {
        GeometryReader { box in
            let w = box.size.width, h = box.size.height, unit = min(w, h), type = pow(unit / 170, 0.6)
            ZStack {
                if custom.who != .none, let face {
                    Image(uiImage: face).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit()
                        .frame(width: unit * custom.faceSize, height: unit * custom.faceSize)
                        .modifier(Dragged(part: .face, size: box.size, moved: moved))
                        .position(x: w * custom.faceX, y: h * custom.faceY)
                }
                if !words.isEmpty {
                    Text(words)
                        .font(.system(size: custom.wordsSize * type, weight: .bold, design: custom.round ? .rounded : .default))
                        .multilineTextAlignment(.center)
                        .lineLimit(5).minimumScaleFactor(0.5)
                        .foregroundStyle(Color(hex: custom.ink))
                        .padding(.horizontal, custom.bubble ? 14 * type : 0).padding(.vertical, custom.bubble ? 9 * type : 0)
                        .background { if custom.bubble { RoundedRectangle(cornerRadius: 20 * type).fill(Color(hex: custom.ink == 0xFFFFFF ? 0x1C1C1E : 0xFFFFFF).opacity(0.86)) } }
                        .frame(maxWidth: custom.size == .medium && custom.who != .none ? w * 0.56 : w * 0.88, maxHeight: h * 0.9)
                        .fixedSize(horizontal: false, vertical: true)
                        .modifier(Dragged(part: .words, size: box.size, moved: moved))
                        .position(x: w * custom.wordsX, y: h * custom.wordsY)
                }
            }
            .frame(width: w, height: h)
            .coordinateSpace(.named("widget"))
        }
        .environment(\.layoutDirection, .leftToRight)                                      // places count from the left in every language
    }

    private struct Dragged: ViewModifier {
        var part: Part
        var size: CGSize
        var moved: ((Part, CGPoint) -> Void)?
        func body(content: Content) -> some View {
            if let moved {
                content.contentShape(.rect).gesture(DragGesture(minimumDistance: 2, coordinateSpace: .named("widget")).onChanged { drag in
                    let x = min(1, max(0, drag.location.x / size.width)), y = min(1, max(0, drag.location.y / size.height))
                    moved(part, CGPoint(x: abs(x - 0.5) < 0.025 ? 0.5 : x, y: abs(y - 0.5) < 0.025 ? 0.5 : y))      // holds on to the middle
                })
            } else { content }
        }
    }
}

// MARK: Choosing one on the Home Screen

struct CustomEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "ودجت"
    static let defaultQuery = CustomQuery()
    var id: String
    var title: String
    var size: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)", subtitle: "\(size)") }
    init(_ custom: Custom) { (id, title, size) = (custom.id.uuidString, custom.title, custom.size.name) }
}

struct CustomQuery: EntityQuery {
    func entities(for ids: [String]) async throws -> [CustomEntity] { Custom.all().filter { ids.contains($0.id.uuidString) }.map(CustomEntity.init) }
    func suggestedEntities() async throws -> [CustomEntity] { Custom.all().map(CustomEntity.init) }
}

struct PickCustom: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "ودجتي"
    static let description = IntentDescription("اختر واحد من اللي سويتها في Alike")
    @Parameter(title: "الودجت") var which: CustomEntity?
}

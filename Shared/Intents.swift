import AppIntents
import SwiftUI
import WidgetKit

/// Things Siri, Shortcuts and the Control Center can open in the app.
enum AlikeAction: String, AppEnum {
    case panel, study, watch, stickers

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "شي في Alike"
    static var caseDisplayRepresentations: [AlikeAction: DisplayRepresentation] = [
        .panel: DisplayRepresentation(title: "قل له", image: .init(systemName: "sparkles")),
        .study: DisplayRepresentation(title: "ذاكر معي", image: .init(systemName: "book.fill")),
        .watch: DisplayRepresentation(title: "يتابع معي", image: .init(systemName: "sofa.fill")),
        .stickers: DisplayRepresentation(title: "ملصقاتي", image: .init(systemName: "face.smiling.inverse")),
    ]
}

/// Opens the app and leaves a note of what to show; the app reads it when it comes up.
struct OpenAlikeIntent: AppIntent {
    static var title: LocalizedStringResource = "افتح في Alike"
    static var openAppWhenRun = true

    @Parameter(title: "وش تبي", default: .panel) var action: AlikeAction

    init() {}
    init(_ action: AlikeAction) { self.action = action }

    func perform() async throws -> some IntentResult {
        Shared.save(Data(action.rawValue.utf8), as: "pending-action")
        return .result()
    }
}

/// Buttons for the Control Center and the lock screen.
struct PanelControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "alike.panel") {
            ControlWidgetButton(action: OpenAlikeIntent(.panel)) { Label("قل له", systemImage: "sparkles") }
        }
        .displayName("قل له")
        .description("يفتح لوحة Alike")
    }
}

struct StudyControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "alike.study") {
            ControlWidgetButton(action: OpenAlikeIntent(.study)) { Label("ذاكر معي", systemImage: "book.fill") }
        }
        .displayName("ذاكر معي")
        .description("يبدأ جلسة مذاكرة مع وجهك")
    }
}

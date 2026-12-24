import AppIntents

/// What Siri knows without any setting up.
struct AlikeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenAlikeIntent(.panel), phrases: ["قل لـ \(.applicationName)", "افتح لوحة \(.applicationName)", "Open \(.applicationName)"],
                    shortTitle: "قل له", systemImageName: "sparkles")
        AppShortcut(intent: OpenAlikeIntent(.study), phrases: ["ذاكر معي في \(.applicationName)", "Study with \(.applicationName)"],
                    shortTitle: "ذاكر معي", systemImageName: "book.fill")
        AppShortcut(intent: OpenAlikeIntent(.watch), phrases: ["تابع معي في \(.applicationName)", "Watch with \(.applicationName)"],
                    shortTitle: "يتابع معي", systemImageName: "sofa.fill")
        AppShortcut(intent: OpenAlikeIntent(.stickers), phrases: ["ملصقاتي في \(.applicationName)", "\(.applicationName) stickers"],
                    shortTitle: "ملصقاتي", systemImageName: "face.smiling.inverse")
    }
}

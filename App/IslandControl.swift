import ActivityKit
import UserNotifications

/// Starts, changes and ends what the island shows. Only this phone: no pushes from a server.
@MainActor enum IslandControl {
    static var allowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    @discardableResult
    static func start(_ kind: IslandAttributes.Kind, colour: Int, _ state: IslandAttributes.ContentState, stale: Date? = nil) -> Activity<IslandAttributes>? {
        end(kind)
        guard allowed else { return nil }
        return try? Activity.request(attributes: IslandAttributes(kind: kind, colour: colour), content: ActivityContent(state: state, staleDate: stale), pushType: nil)
    }

    static func update(_ kind: IslandAttributes.Kind, _ state: IslandAttributes.ContentState, alert: String? = nil) {
        for one in Activity<IslandAttributes>.activities where one.attributes.kind == kind {
            Task {
                let note = alert.map { AlertConfiguration(title: LocalizedStringResource(stringLiteral: state.title), body: LocalizedStringResource(stringLiteral: $0), sound: .default) }
                await one.update(ActivityContent(state: state, staleDate: nil), alertConfiguration: note)
            }
        }
    }

    static func end(_ kind: IslandAttributes.Kind) {
        for one in Activity<IslandAttributes>.activities where one.attributes.kind == kind {
            Task { await one.end(nil, dismissalPolicy: .immediate) }
        }
    }

    /// A plain notification as well, for when the island is off or the app is closed. Kept apart from the mood and exam ones.
    static func notify(_ id: String, title: String, body: String, at date: Date) {
        let note = UNMutableNotificationContent()
        note.title = title
        note.body = body
        note.sound = .default
        note.interruptionLevel = .timeSensitive
        let wait = max(1, date.timeIntervalSinceNow)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "own.\(id)", content: note, trigger: UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false)))
    }

    static func unnotify(_ id: String) { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["own.\(id)"]) }
}

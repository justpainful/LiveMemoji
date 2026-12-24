import ActivityKit
import UserNotifications

/// Starts, changes and ends what the island shows. Only this phone: no pushes from a server.
@MainActor enum IslandControl {
    static var allowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    @discardableResult
    static func start(_ kind: IslandAttributes.Kind, colour: Int, _ state: IslandAttributes.ContentState, stale: Date? = nil) -> Activity<IslandAttributes>? {
        end(kind)
        guard allowed else { return nil }
        return try? Activity.request(attributes: IslandAttributes(kind: kind, colour: colour), content: ActivityContent(state: state.withPicture(), staleDate: stale), pushType: nil)
    }

    static func update(_ kind: IslandAttributes.Kind, _ state: IslandAttributes.ContentState, alert: String? = nil) {
        for one in Activity<IslandAttributes>.activities where one.attributes.kind == kind {
            Task {
                let note = alert.map { AlertConfiguration(title: LocalizedStringResource(stringLiteral: state.title), body: LocalizedStringResource(stringLiteral: $0), sound: .default) }
                await one.update(ActivityContent(state: state.withPicture(), staleDate: state.until), alertConfiguration: note)
            }
        }
    }

    /// A study round or an episode whose time has passed goes away when the app opens, since nothing runs while it is closed.
    static func endFinished() {
        for one in Activity<IslandAttributes>.activities where one.attributes.kind == .study || one.attributes.kind == .episode {
            guard let until = one.content.state.until, until.addingTimeInterval(one.attributes.kind == .episode ? 3 * 3600 : 0) < .now else { continue }
            Task { await one.end(nil, dismissalPolicy: .immediate) }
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

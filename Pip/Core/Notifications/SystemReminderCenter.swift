import Foundation
@preconcurrency import UserNotifications

/// Reminders as notifications the phone shows by itself, with or without a connection.
///
/// Must exist before the app has finished launching, or iOS drops the tap on a
/// notification that opened the app.
@MainActor
final class SystemReminderCenter: NSObject, ReminderCenter {
    var opened: (([UUID]) -> Void)? {
        didSet {
            guard let missed, let opened else { return }
            self.missed = nil
            opened(missed)
        }
    }

    /// A tap that nobody was listening for yet.
    private var missed: [UUID]?
    private let center = UNUserNotificationCenter.current()
    private nonisolated static let habitsKey = "habits"

    override init() {
        super.init()
        center.delegate = self
    }

    func permission() async -> ReminderPermission {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .denied
        default: .allowed
        }
    }

    func askPermission() async -> ReminderPermission {
        let isAllowed = try? await center.requestAuthorization(options: [.alert, .sound])
        return isAllowed == true ? .allowed : .denied
    }

    func replaceAll(with plans: [ReminderPlan]) async {
        center.removeAllPendingNotificationRequests()
        // Whoever is in the app has no use for old ones.
        center.removeAllDeliveredNotifications()
        for plan in plans {
            let content = UNMutableNotificationContent()
            content.title = plan.title
            content.body = plan.body
            content.sound = .default
            content.userInfo = [Self.habitsKey: plan.habitIDs.map(\.uuidString)]
            // Without a time zone: 8:30 stays 8:30 when the user travels.
            let moment = DateComponents(
                year: plan.day.year, month: plan.day.month, day: plan.day.day,
                hour: plan.time.hour, minute: plan.time.minute)
            let trigger = UNCalendarNotificationTrigger(dateMatching: moment, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: plan.id, content: content, trigger: trigger))
        }
    }

    private func tapped(_ habits: [UUID]) {
        if let opened { opened(habits) } else { missed = habits }
    }
}

extension SystemReminderCenter: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let habits = response.notification.request.content.userInfo[Self.habitsKey] as? [String] ?? []
        let ids = habits.compactMap(UUID.init(uuidString:))
        Task { @MainActor in self.tapped(ids) }
        completionHandler()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}

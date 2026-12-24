#if DEBUG
import Foundation

/// Stands in for the system in tests, previews and screenshots.
@MainActor
final class DemoReminderCenter: ReminderCenter {
    var opened: (([UUID]) -> Void)?
    /// What the system would say now.
    var current = ReminderPermission.notAsked
    /// What the user answers when asked.
    var answer = ReminderPermission.allowed
    private(set) var timesAsked = 0
    private(set) var plans: [ReminderPlan] = []

    func permission() async -> ReminderPermission { current }

    func askPermission() async -> ReminderPermission {
        timesAsked += 1
        current = answer
        return answer
    }

    func replaceAll(with plans: [ReminderPlan]) async { self.plans = plans }
}
#endif

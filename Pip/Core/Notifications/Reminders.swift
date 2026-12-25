import Foundation
import Observation

enum ReminderPermission: Sendable { case notAsked, denied, allowed }

/// The system's notifications, or a stand-in.
@MainActor
protocol ReminderCenter: AnyObject {
    /// Called with the habits of a reminder that was tapped.
    var opened: (([UUID]) -> Void)? { get set }

    func permission() async -> ReminderPermission
    func askPermission() async -> ReminderPermission
    /// Makes these the only reminders there are.
    func replaceAll(with plans: [ReminderPlan]) async
}

/// Keeps the phone's reminders in step with the habits, whether they were changed
/// here or arrived from another device.
@MainActor
@Observable
final class Reminders {
    /// The user turned notifications off, so reminders stay silent.
    private(set) var isDenied = false
    /// The habits of a tapped reminder, until somebody has shown them.
    var opened: [UUID] = []

    @ObservationIgnored private let habits: any HabitRepository
    @ObservationIgnored private let center: any ReminderCenter
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var updating: Task<Void, Never>?
    @ObservationIgnored private var isStale = false

    init(
        habits: any HabitRepository, events: AppEventBus, center: any ReminderCenter, preferences: Preferences,
        now: @escaping () -> Date = { .now }
    ) {
        self.habits = habits
        self.center = center
        self.preferences = preferences
        self.now = now
        center.opened = { [weak self] in self?.opened = $0 }
        let stream = events.events()
        // Ends by itself once this is gone.
        Task { [weak self] in
            for await event in stream {
                guard let self else { return }
                switch event {
                case .habitCreated, .habitUpdated, .habitDeleted, .habitCompleted, .habitCompletionUndone, .habitsSynced:
                    self.refresh()
                case .habitStarted, .habitStartFinished, .habitProgressed, .checkedIn, .badgeEarned, .profileChanged:
                    break
                }
            }
        }
    }

    /// Call when the app comes back, and after habits changed without an event.
    func refresh() {
        isStale = true
        guard updating == nil else { return }
        updating = Task {
            while isStale {
                isStale = false
                await update()
            }
            updating = nil
        }
    }

    /// Waits for what `refresh` started.
    func settle() async { await updating?.value }

    private func update() async {
        // If the habits can't be read, the reminders already set are the best there are.
        guard let plans = try? upcoming() else { return }
        var permission = await center.permission()
        // Only once they want to hear from Pip: a habit with a time, or the summary,
        // which is off to begin with. The rest comes along without asking.
        let isWanted = plans.contains { $0.kind == .habits } || preferences.isSummingUp
        if permission == .notAsked && isWanted { permission = await center.askPermission() }
        isDenied = permission == .denied
        // Something changed while waiting for an answer; the next round has the news.
        guard !isStale else { return }
        await center.replaceAll(with: permission == .allowed ? plans : [])
    }

    private func upcoming() throws -> [ReminderPlan] {
        let now = now()
        let today = LocalDay(now)
        let all = try habits.habits()
        guard !all.isEmpty else { return [] }
        let time = TimeOfDay(now)
        let targets = Dictionary(all.map { ($0.id, $0.goal.target) }, uniquingKeysWith: { first, _ in first })
        let week = try habits.entries(from: today.startOfWeek, through: today)
            .filter { entry in targets[entry.habitID].map { entry.value >= $0 } ?? false }
        let done = week.filter { $0.day == today }
        let reminders = !preferences.isReminding ? [] : ReminderPlan.upcoming(
            for: all, done: Set(done.map(\.habitID)),
            doneForWeek: Set(all.filter { habit in habit.isDoneForWeek(week.count { $0.habitID == habit.id }) }.map(\.id)),
            today: today, now: time)
        let others = [
            preferences.isSummingUp ? ReminderPlan.summary(doneToday: done.count, today: today, now: time) : nil,
            preferences.isCelebrating ? ReminderPlan.week(doneThisWeek: week.count, today: today, now: time) : nil,
            preferences.isInviting ? ReminderPlan.invitation(today: today) : nil,
        ]
        return reminders + others.compactMap { $0 }
    }
}

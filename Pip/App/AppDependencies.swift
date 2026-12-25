import Foundation
import Supabase
import SwiftData

/// Builds the app's long-lived objects in one place. Features receive what they
/// need from here instead of reaching for singletons.
@MainActor
final class AppDependencies {
    let events: AppEventBus
    let habits: any HabitRepository
    /// `nil` when no Supabase project is configured; the app then stays local.
    let accounts: AccountModel?
    let reminders: Reminders
    let visits: Visits
    let preferences: Preferences
    let usage: Usage

    /// - Parameter backend: the account and its data, which are one service.
    init(
        container: ModelContainer, backend: (any AccountService & SyncRemote & UsageRemote)?,
        reminderCenter: any ReminderCenter, visits: Visits = Visits(last: nil),
        preferences: Preferences = Preferences(defaults: nil), defaults: UserDefaults? = nil
    ) {
        // One context for both, so that each sees what the other saved.
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let events = AppEventBus()
        self.events = events
        self.visits = visits
        self.preferences = preferences
        habits = LocalHabitRepository(context: context, events: events)
        reminders = Reminders(habits: habits, events: events, center: reminderCenter, preferences: preferences)
        let usage = Usage(remote: backend, events: events, preferences: preferences, defaults: defaults)
        self.usage = usage
        accounts = backend.map { backend in
            let store = SyncStore(context: context)
            return AccountModel(
                service: backend, store: store,
                syncer: Syncer(store: store, remote: backend, events: events))
        }
        accounts?.madeAccount = { usage.note(.accountCreated) }
    }

    static func live() throws -> AppDependencies {
        let backend = try SupabaseConfiguration.fromBundle().map {
            SupabaseBackend(client: SupabaseClient(configuration: $0))
        }
        return AppDependencies(
            container: try PipModelContainer.make(), backend: backend, reminderCenter: SystemReminderCenter(),
            visits: Visits(defaults: .standard), preferences: Preferences(defaults: .standard),
            defaults: .standard)
    }

    static func forLaunch() throws -> AppDependencies {
        #if DEBUG
        // For UI tests and screenshots; nothing is written to disk or sent anywhere.
        if let demo { return demo }
        #endif
        return try live()
    }
}

#if DEBUG
extension AppDependencies {
    private static var demo: AppDependencies? {
        let arguments = Set(CommandLine.arguments)
        let isAway = arguments.contains("-pip-away")
        let hasHistory = isAway || arguments.contains("-pip-history")
        guard hasHistory || arguments.contains("-pip-new") else { return nil }
        // Reminders that really arrive, the first one within minutes.
        let isReminding = arguments.contains("-pip-real-reminders")
        let demo = preview(
            withHistory: hasHistory, daysAway: isAway ? 5 : 0,
            reminder: isReminding ? TimeOfDay(.now.addingTimeInterval(150)).description : "20:30",
            reminderCenter: isReminding ? SystemReminderCenter() : DemoReminderCenter())
        if arguments.contains("-pip-dark") { demo.preferences.appearance = .dark }
        return demo
    }

    /// The account that can be signed in to has a week of history, too.
    static func preview(
        withHistory: Bool, daysAway: Int = 0, reminder: String = "20:30",
        reminderCenter: any ReminderCenter = DemoReminderCenter()
    ) -> AppDependencies {
        let backend = DemoBackend()
        let elsewhere = AppDependencies(
            container: try! PipModelContainer.make(.memory), backend: nil, reminderCenter: DemoReminderCenter())
        try! elsewhere.addHistory()
        try! backend.fill(from: elsewhere.habits)

        let dependencies = AppDependencies(
            container: try! PipModelContainer.make(.memory), backend: backend, reminderCenter: reminderCenter,
            visits: Visits(last: LocalDay(.now).adding(days: -daysAway)))
        if withHistory { try! dependencies.addHistory(daysAway: daysAway, reminder: reminder) }
        return dependencies
    }

    private func addHistory(daysAway: Int = 0, reminder: String = "20:30") throws {
        let start = LocalDay(.now).adding(days: -6 - daysAway)
        let earlier = 35
        let history: [[Int]] = [
            [5, 6, 6, 4, 3, 5, 2], [3_000, 2_000, 3_000, 0, 1_500, 3_000, 3_000],
            [10, 4, 0, 10, 6, 10, 4], [5, 0, 5, 0, 0, 5, 0],
        ]
        for (index, values) in history.enumerated() {
            var habit = HabitSuggestion.all[index].habit(
                startingOn: start.adding(days: -earlier), createdAt: .now.addingTimeInterval(Double(index)))
            if habit.name == "Read" { habit.reminderTime = reminder }
            try habits.create(habit)
            for (offset, value) in values.enumerated() {
                try habits.log(habitID: habit.id, on: start.adding(days: offset), value: value)
            }
            // The weeks before, a little less every time. Reading went best.
            for offset in 1...earlier where (offset * (index + 3) + index) % 7 < [4, 3, 6, 2][index] {
                let value = values[(offset + index) % 7]
                try habits.log(
                    habitID: habit.id, on: start.adding(days: -offset), value: habit.name == "Read" ? 10 : value)
            }
            if habit.name == "Read" && daysAway == 0 {
                for _ in 1...2 { try habits.start(habitID: habit.id, kind: .twoMinute) }
            }
        }
    }
}
#endif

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

    /// - Parameter backend: the account and its data, which are one service.
    init(
        container: ModelContainer, backend: (any AccountService & SyncRemote)?, reminderCenter: any ReminderCenter
    ) {
        // One context for both, so that each sees what the other saved.
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let events = AppEventBus()
        self.events = events
        habits = LocalHabitRepository(context: context, events: events)
        reminders = Reminders(habits: habits, events: events, center: reminderCenter)
        accounts = backend.map { backend in
            let store = SyncStore(context: context)
            return AccountModel(
                service: backend, store: store,
                syncer: Syncer(store: store, remote: backend, events: events))
        }
    }

    static func live() throws -> AppDependencies {
        let backend = try SupabaseConfiguration.fromBundle().map {
            SupabaseBackend(client: SupabaseClient(configuration: $0))
        }
        return AppDependencies(container: try PipModelContainer.make(), backend: backend, reminderCenter: SystemReminderCenter())
    }

    static func forLaunch() throws -> AppDependencies {
        #if DEBUG
        // For UI tests and screenshots; nothing is written to disk or sent anywhere.
        if CommandLine.arguments.contains("-pip-new") { return preview(withHistory: false) }
        if CommandLine.arguments.contains("-pip-history") { return preview(withHistory: true) }
        #endif
        return try live()
    }
}

#if DEBUG
extension AppDependencies {
    /// The account that can be signed in to has a week of history, too.
    static func preview(withHistory: Bool) -> AppDependencies {
        let backend = DemoBackend()
        let elsewhere = AppDependencies(
            container: try! PipModelContainer.make(.memory), backend: nil, reminderCenter: DemoReminderCenter())
        try! elsewhere.addHistory()
        try! backend.fill(from: elsewhere.habits)

        let dependencies = AppDependencies(
            container: try! PipModelContainer.make(.memory), backend: backend, reminderCenter: DemoReminderCenter())
        if withHistory { try! dependencies.addHistory() }
        return dependencies
    }

    private func addHistory() throws {
        let start = LocalDay(.now).adding(days: -6)
        let history: [[Int]] = [
            [5, 6, 6, 4, 3, 5, 2], [3_000, 2_000, 3_000, 0, 1_500, 3_000, 3_000],
            [10, 4, 0, 10, 6, 10, 4], [5, 0, 5, 0, 0, 5, 0],
        ]
        for (index, values) in history.enumerated() {
            var habit = HabitSuggestion.all[index].habit(
                startingOn: start, createdAt: .now.addingTimeInterval(Double(index)))
            if habit.name == "Read" { habit.reminderTime = "20:30" }
            try habits.create(habit)
            for (offset, value) in values.enumerated() {
                try habits.log(habitID: habit.id, on: start.adding(days: offset), value: value)
            }
        }
    }
}
#endif

import Foundation
import Supabase

/// Builds the app's long-lived objects in one place. Features receive what they
/// need from here instead of reaching for singletons.
@MainActor
final class AppDependencies {
    let events: AppEventBus
    let habits: any HabitRepository
    /// `nil` when no Supabase project is configured; the app then stays local.
    let supabase: SupabaseClient?

    init(events: AppEventBus, habits: any HabitRepository, supabase: SupabaseClient?) {
        self.events = events
        self.habits = habits
        self.supabase = supabase
    }

    static func live() throws -> AppDependencies {
        let events = AppEventBus()
        let container = try PipModelContainer.make()
        return AppDependencies(
            events: events,
            habits: LocalHabitRepository(container: container, events: events),
            supabase: try SupabaseConfiguration.fromBundle().map(SupabaseClient.init(configuration:))
        )
    }

    static func forLaunch() throws -> AppDependencies {
        #if DEBUG
        // For UI tests and screenshots; nothing is written to disk.
        if CommandLine.arguments.contains("-pip-new") { return preview(withHistory: false) }
        if CommandLine.arguments.contains("-pip-history") { return preview(withHistory: true) }
        #endif
        return try live()
    }
}

#if DEBUG
extension AppDependencies {
    static func preview(withHistory: Bool) -> AppDependencies {
        let events = AppEventBus()
        let habits = LocalHabitRepository(container: try! PipModelContainer.make(.memory), events: events)
        if withHistory {
            let today = LocalDay(.now)
            let start = today.adding(days: -6)
            let history: [[Int]] = [
                [5, 6, 6, 4, 3, 5, 2], [3_000, 2_000, 3_000, 0, 1_500, 3_000, 3_000],
                [10, 4, 0, 10, 6, 10, 4], [5, 0, 5, 0, 0, 5, 0],
            ]
            for (index, values) in history.enumerated() {
                let habit = HabitSuggestion.all[index].habit(
                    startingOn: start, createdAt: .now.addingTimeInterval(Double(index)))
                try! habits.create(habit)
                for (offset, value) in values.enumerated() {
                    try! habits.log(habitID: habit.id, on: start.adding(days: offset), value: value)
                }
            }
        }
        return AppDependencies(events: events, habits: habits, supabase: nil)
    }
}
#endif

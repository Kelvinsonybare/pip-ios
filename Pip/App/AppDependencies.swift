import Foundation
import Observation
import Supabase

/// Builds the app's long-lived objects in one place. Features receive what they
/// need from here instead of reaching for singletons.
@MainActor
@Observable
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
}

import Foundation

enum HabitRepositoryError: Error, Equatable {
    case invalidHabit
    case habitNotFound
    case startNotFound
}

/// The only way features read or change habits.
@MainActor
protocol HabitRepository {
    func habits() throws -> [Habit]
    func create(_ habit: Habit) throws
    func update(_ habit: Habit) throws
    /// Deletes the habit and its history. To keep the history, pause it instead.
    func delete(habitID: UUID) throws

    func completions(from first: LocalDay, through last: LocalDay) throws -> [HabitCompletion]
    /// Completing the same day twice changes nothing and returns the original.
    @discardableResult
    func complete(habitID: UUID, on day: LocalDay) throws -> HabitCompletion
    func undoCompletion(habitID: UUID, on day: LocalDay) throws

    func starts(habitID: UUID) throws -> [HabitStart]
    /// Records that the user began. Never completes the habit.
    @discardableResult
    func start(habitID: UUID, kind: HabitStart.Kind) throws -> HabitStart
    /// Records how a start went.
    func finishStart(id: UUID, durationSeconds: Int?, completedStartAction: Bool) throws
}

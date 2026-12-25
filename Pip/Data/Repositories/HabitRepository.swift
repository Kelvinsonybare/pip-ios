import Foundation

enum HabitRepositoryError: Error, Equatable {
    case invalidHabit
    case habitNotFound
    case startNotFound
    case invalidFirstStep
    case invalidProfile
}

/// The only way features read or change habits.
@MainActor
protocol HabitRepository {
    func habits() throws -> [Habit]
    func create(_ habit: Habit) throws
    func update(_ habit: Habit) throws
    /// Deletes the habit and its history. To keep the history, pause it instead.
    func delete(habitID: UUID) throws

    func entries(from first: LocalDay, through last: LocalDay) throws -> [HabitEntry]
    /// Sets how much was done on a day. Zero, or less, removes the entry.
    /// Setting the same value again changes nothing.
    func log(habitID: UUID, on day: LocalDay, value: Int) throws

    /// Only the ones that people chose themselves.
    func firstSteps() throws -> [HabitFirstStep]
    /// `nil` goes back to what Pip suggests.
    func setFirstStep(_ title: String?, habitID: UUID) throws

    func starts(habitID: UUID) throws -> [HabitStart]
    /// Records that the user began. Never completes the habit.
    @discardableResult
    func start(habitID: UUID, kind: HabitStart.Kind) throws -> HabitStart
    /// Records how a start went.
    func finishStart(id: UUID, durationSeconds: Int?, completedStartAction: Bool) throws

    /// Oldest first.
    func checkIns() throws -> [CheckIn]
    func checkIn(on day: LocalDay) throws -> CheckIn?
    /// Replaces an earlier one of the same day.
    func save(_ checkIn: CheckIn) throws

    func profile() throws -> Profile
    func save(_ profile: Profile) throws

    /// Earned by `log` and `finishStart`.
    func rewards() throws -> [Reward]
}

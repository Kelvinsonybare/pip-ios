import Foundation
import Observation

struct DayValue: Identifiable {
    let day: LocalDay
    let value: Int
    var id: LocalDay { day }
}

/// Today, as every screen sees it.
@MainActor
@Observable
final class DayModel {
    private(set) var today: LocalDay
    /// Every habit, also the ones that are paused or not for today.
    private(set) var all: [Habit] = []
    /// Today's.
    private(set) var habits: [Habit] = []
    private(set) var focusID: UUID?
    var saveFailed = false

    private var values: [UUID: [LocalDay: Int]] = [:]
    /// The ones that were chosen, not suggested.
    private var firstSteps: [UUID: String] = [:]
    @ObservationIgnored private let repository: any HabitRepository

    init(repository: any HabitRepository, today: LocalDay = LocalDay(.now)) {
        self.repository = repository
        self.today = today
        load()
    }

    // MARK: Reading

    /// The habit the dashboard is about.
    var focus: Habit? { habits.first { $0.id == focusID } }
    var others: [Habit] { habits.filter { $0.id != focusID } }
    var doneCount: Int { habits.count { isDone($0) } }

    func value(_ habit: Habit, on day: LocalDay? = nil) -> Int {
        values[habit.id]?[day ?? today] ?? 0
    }

    func isDone(_ habit: Habit) -> Bool { value(habit) >= habit.goal.target }

    /// 0 to 1, however far past the goal the user goes.
    func progress(_ habit: Habit) -> Double {
        min(Double(value(habit)) / Double(habit.goal.target), 1)
    }

    /// A small way to begin.
    func firstStep(of habit: Habit) -> StartAction { .of(habit, chosen: firstSteps[habit.id]) }
    /// `nil` when Pip suggests it.
    func chosenFirstStep(of habit: Habit) -> String? { firstSteps[habit.id] }

    func week(of habit: Habit) -> [DayValue] {
        (-6...0).map { offset in
            let day = today.adding(days: offset)
            return DayValue(day: day, value: value(habit, on: day))
        }
    }

    // MARK: Changing

    func load() {
        attempt {
            all = try repository.habits()
            habits = all.filter { $0.isScheduled(on: today) }
            firstSteps = Dictionary(uniqueKeysWithValues: try repository.firstSteps().map { ($0.habitID, $0.title) })
            values = [:]
            for entry in try repository.entries(from: today.adding(days: -6), through: today) {
                values[entry.habitID, default: [:]][entry.day] = entry.value
            }
        }
        if focus == nil { focusID = (habits.first { !isDone($0) } ?? habits.first)?.id }
    }

    /// Call when the app comes back; the day may have changed meanwhile.
    func refresh(today: LocalDay = LocalDay(.now)) {
        guard today != self.today else { return }
        self.today = today
        load()
    }

    func add(_ suggestions: [HabitSuggestion]) {
        attempt {
            for (index, suggestion) in suggestions.enumerated() {
                // A millisecond apart, to keep the order they were chosen in.
                let created = Date.now.addingTimeInterval(Double(index) / 1000)
                try repository.create(suggestion.habit(startingOn: today, createdAt: created))
            }
        }
        load()
    }

    /// Adds or changes a habit, and shows it if it is for today.
    /// - Parameter firstStep: `nil` leaves it to Pip.
    /// - Returns: whether it was saved.
    func save(_ habit: Habit, firstStep: String? = nil) -> Bool {
        let isSaved = attempt {
            if all.contains(where: { $0.id == habit.id }) {
                try repository.update(habit)
            } else {
                try repository.create(habit)
            }
            try repository.setFirstStep(firstStep, habitID: habit.id)
        }
        load()
        if isSaved { select(habit.id) }
        return isSaved
    }

    func delete(_ habit: Habit) -> Bool {
        let isDeleted = attempt { try repository.delete(habitID: habit.id) }
        load()
        return isDeleted
    }

    /// Does nothing if the habit is not for today.
    func select(_ id: UUID) {
        if habits.contains(where: { $0.id == id }) { focusID = id }
    }

    // MARK: Starting

    /// Records that the habit was begun, which never completes it.
    func begin(_ habit: Habit, _ kind: HabitStart.Kind) -> HabitStart? {
        var start: HabitStart?
        attempt { start = try repository.start(habitID: habit.id, kind: kind) }
        return start
    }

    /// - Returns: whether it was saved.
    func finish(_ start: HabitStart, seconds: Int?, didStep: Bool) -> Bool {
        attempt { try repository.finishStart(id: start.id, durationSeconds: seconds, completedStartAction: didStep) }
    }

    // MARK: Doing

    /// All of it, in one go.
    func complete(_ habit: Habit) { change(habit, by: max(habit.goal.target - value(habit), 0)) }

    func addStep(to habit: Habit) { change(habit, by: habit.goal.step) }
    func removeStep(from habit: Habit) { change(habit, by: -habit.goal.step) }

    private func change(_ habit: Habit, by amount: Int) {
        var new = max(value(habit) + amount, 0)
        if case .once = habit.goal { new = min(new, 1) }
        attempt {
            try repository.log(habitID: habit.id, on: today, value: new)
            values[habit.id, default: [:]][today] = new
        }
    }

    @discardableResult
    private func attempt(_ work: () throws -> Void) -> Bool {
        do {
            try work()
            return true
        } catch {
            saveFailed = true
            return false
        }
    }
}

import Foundation

/// Everything that was ever done, ready to be looked at. Counts what happened and
/// never what didn't.
struct History {
    /// How this week went next to the one before it.
    enum Trend: Equatable { case fresh, steady, more }

    let habits: [Habit]
    let today: LocalDay
    private var values: [LocalDay: [UUID: Int]] = [:]
    private var starts: [LocalDay: [UUID: Int]] = [:]

    init(habits: [Habit], entries: [HabitEntry], starts: [HabitStart], today: LocalDay) {
        self.habits = habits
        self.today = today
        for entry in entries where entry.value > 0 { values[entry.day, default: [:]][entry.habitID] = entry.value }
        for start in starts { self.starts[LocalDay(start.startedAt), default: [:]][start.habitID, default: 0] += 1 }
    }

    /// The first month there is something to see in.
    var firstMonth: Month {
        let firsts = [habits.map(\.startDate).min(), values.keys.min(), starts.keys.min()].compactMap { $0 }
        return Month(min(firsts.min() ?? today, today))
    }

    // MARK: A day

    func value(_ habit: Habit, on day: LocalDay) -> Int { values[day]?[habit.id] ?? 0 }
    func isDone(_ habit: Habit, on day: LocalDay) -> Bool { value(habit, on: day) >= habit.goal.target }
    func hasStarted(_ habit: Habit, on day: LocalDay) -> Bool { starts[day]?[habit.id] != nil }

    /// What was done on a day, 0 to 1, of what was planned.
    func share(on day: LocalDay, of habit: Habit? = nil) -> Double {
        let habits = chosen(habit)
        let done = habits.reduce(0) { $0 + min(Double(value($1, on: day)) / Double($1.goal.target), 1) }
        guard done > 0 else { return 0 }
        // Something done on a day off, or since paused, counts as much as the rest.
        let planned = habits.count { value($0, on: day) > 0 || $0.isPlanned(on: day) }
        return done / Double(planned)
    }

    // MARK: A stretch of days

    func doneCount(_ days: [LocalDay], of habit: Habit? = nil) -> Int {
        let habits = chosen(habit)
        return days.reduce(0) { count, day in count + habits.count { isDone($0, on: day) } }
    }

    func startCount(_ days: [LocalDay], of habit: Habit? = nil) -> Int {
        let habits = chosen(habit)
        return days.reduce(0) { count, day in count + habits.reduce(0) { $0 + (starts[day]?[$1.id] ?? 0) } }
    }

    /// The seven days up to and including today.
    var week: [LocalDay] { (-6...0).map(today.adding(days:)) }

    func trend(of habit: Habit? = nil) -> Trend {
        let now = doneCount(week, of: habit)
        let before = doneCount(week.map { $0.adding(days: -7) }, of: habit)
        if now == 0 && before == 0 { return .fresh }
        return before > 0 && now > before ? .more : .steady
    }

    private func chosen(_ habit: Habit?) -> [Habit] { habit.map { [$0] } ?? habits }
}

private extension Habit {
    /// A number of times a week can be on any day, so no single day needs it.
    func isPlanned(on day: LocalDay) -> Bool {
        if case .weeklyTarget = frequency { return false }
        return isScheduled(on: day)
    }
}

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
    /// When something was finished, if it was noted down on the day itself.
    private var hours: [LocalDay: [UUID: Int]] = [:]
    /// The days on which the small first step was done.
    private var firstSteps: [LocalDay: Set<UUID>] = [:]

    init(habits: [Habit], entries: [HabitEntry], starts: [HabitStart], today: LocalDay) {
        self.habits = habits
        self.today = today
        for entry in entries where entry.value > 0 { values[entry.day, default: [:]][entry.habitID] = entry.value }
        for entry in entries where LocalDay(entry.loggedAt) == entry.day {
            hours[entry.day, default: [:]][entry.habitID] = TimeOfDay(entry.loggedAt).hour
        }
        for start in starts {
            let day = LocalDay(start.startedAt)
            self.starts[day, default: [:]][start.habitID, default: 0] += 1
            if start.completedStartAction { firstSteps[day, default: []].insert(start.habitID) }
        }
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

    // MARK: What stands out

    /// Up to two things that go well, once there is enough to tell.
    func insights(of habit: Habit? = nil) -> [Insight] {
        let habits = chosen(habit)
        let days = (0..<56).map { today.adding(days: -$0) }
        let done = days.flatMap { day in habits.filter { isDone($0, on: day) }.map { (day: day, habit: $0.id) } }
        guard done.count >= 8 else { return [] }
        var insights: [Insight] = []

        let begun = done.count { firstSteps[$0.day]?.contains($0.habit) ?? false }
        if begun >= 3 { insights.append(.startingSmall(begun)) }

        let weekdays = Dictionary(grouping: done, by: \.day.weekday).mapValues(\.count)
        if let best = weekdays.max(by: { ($0.value, $1.key.rawValue) < ($1.value, $0.key.rawValue) }),
           best.value >= 3, Double(best.value) >= 1.4 * Double(done.count) / 7 {
            insights.append(.weekday(best.key))
        }

        let times = done.compactMap { hours[$0.day]?[$0.habit] }.map(Insight.Part.init(hour:))
        for part in Insight.Part.allCases where times.count >= 8 && times.count(where: { $0 == part }) * 5 >= times.count * 3 {
            insights.append(.time(part))
        }
        return Array(insights.prefix(2))
    }

    private func chosen(_ habit: Habit?) -> [Habit] { habit.map { [$0] } ?? habits }
}

/// Something that somebody can build on. Never what doesn't work.
enum Insight: Hashable {
    enum Part: CaseIterable {
        case morning, afternoon, evening

        init(hour: Int) {
            self = switch hour {
            case 4..<12: .morning
            case 12..<18: .afternoon
            default: .evening
            }
        }
    }

    case startingSmall(Int)
    case weekday(Weekday)
    case time(Part)

    var text: String {
        switch self {
        case .startingSmall(let times): String(localized: "Starting small led to finishing \(times) times.")
        case .weekday(let day): String(localized: "\(day.name) is a good day for you.")
        case .time(.morning): String(localized: "Mornings suit you best.")
        case .time(.afternoon): String(localized: "Afternoons suit you best.")
        case .time(.evening): String(localized: "Evenings suit you best.")
        }
    }
}

private extension Habit {
    /// A number of times a week can be on any day, so no single day needs it.
    func isPlanned(on day: LocalDay) -> Bool {
        if case .weeklyTarget = frequency { return false }
        return isScheduled(on: day)
    }
}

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
    /// How they want to go about today, if they said.
    private(set) var energy: Energy?
    /// Every habit is in view after all, on a lighter day.
    private(set) var isShowingAll = false
    /// Goes up whenever there may be something else to show.
    private(set) var changes = 0
    var saveFailed = false

    private(set) var profile = Profile()
    private(set) var points = 0
    private(set) var badges: Set<Badge> = []
    /// The habit that a clock is running for, if any.
    private(set) var clock: MinuteClock?

    private var values: [UUID: [LocalDay: Int]] = [:]
    /// Today's habits, the ones that go best first.
    private var easiest: [UUID] = []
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
    var others: [Habit] { kept.filter { $0.id != focusID } }
    var doneCount: Int { kept.count { isDone($0) } }

    /// The habits that today is about. On a lighter day these are the ones that go
    /// best, and whatever is done anyway.
    var kept: [Habit] {
        guard !isShowingAll, let limit = energy?.limit, habits.count > limit else { return habits }
        let chosen = easiest.prefix(limit)
        return habits.filter { chosen.contains($0.id) || isDone($0) }
    }
    /// Whether some habits can wait.
    var isLighter: Bool { kept.count < habits.count }
    /// The one to suggest first.
    var easiestHabit: Habit? {
        let open = easiest.compactMap { id in habits.first { $0.id == id } }
        return open.first { !isDone($0) } ?? open.first
    }

    func value(_ habit: Habit, on day: LocalDay? = nil) -> Int {
        values[habit.id]?[day ?? today] ?? 0
    }

    /// Whether everything for today is done.
    var isDayDone: Bool { !kept.isEmpty && doneCount == kept.count }

    func isDone(_ habit: Habit) -> Bool { value(habit) >= habit.goal.target }

    /// 0 to 1, however far past the goal the user goes.
    func progress(_ habit: Habit) -> Double {
        min(Double(value(habit)) / Double(habit.goal.target), 1)
    }

    /// Categories that somebody made up themselves.
    var ownCategories: [String] {
        Set(all.map(\.category)).subtracting(HabitCategory.all).sorted()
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
            firstSteps = Dictionary(uniqueKeysWithValues: try repository.firstSteps().map { ($0.habitID, $0.title) })
            values = [:]
            for entry in try repository.entries(from: today.adding(days: -Self.memory), through: today) {
                values[entry.habitID, default: [:]][entry.day] = entry.value
            }
            habits = all.filter { $0.isScheduled(on: today) && !$0.isDoneForWeek(doneEarlierThisWeek($0)) }
            profile = try repository.profile()
            try loadRewards()
            energy = try repository.checkIn(on: today)?.energy
            easiest = habitsByEase()
        }
        chooseFocus()
        changes += 1
    }

    private func loadRewards() throws {
        let rewards = try repository.rewards()
        points = rewards.reduce(0) { $0 + $1.points }
        badges = Set(rewards.compactMap(\.kind.badge))
    }

    /// Not counting today, so that a habit doesn't disappear when it is ticked off.
    private func doneEarlierThisWeek(_ habit: Habit) -> Int {
        (0..<7).map(today.startOfWeek.adding(days:)).count { $0 < today && value(habit, on: $0) >= habit.goal.target }
    }

    /// How many days back matter for today.
    private static let memory = 28

    private func habitsByEase() -> [UUID] {
        let days = (1...Self.memory).map { today.adding(days: -$0) }
        var wins: [UUID: Int] = [:]
        for habit in habits { wins[habit.id] = days.count { value(habit, on: $0) >= habit.goal.target } }
        // In the usual order when they go equally well.
        return habits.enumerated().sorted { first, second in
            let (a, b) = (wins[first.element.id] ?? 0, wins[second.element.id] ?? 0)
            return a == b ? first.offset < second.offset : a > b
        }.map(\.element.id)
    }

    /// Stays with the habit in view for as long as it is there.
    private func chooseFocus() {
        let kept = kept
        guard !kept.contains(where: { $0.id == focusID }) else { return }
        focusID = (kept.first { !isDone($0) } ?? kept.first)?.id
    }

    /// Everything there is to look back on.
    func history() -> History {
        var (entries, starts): ([HabitEntry], [HabitStart]) = ([], [])
        attempt {
            entries = try repository.entries(from: .distantPast, through: today)
            starts = try all.flatMap { try repository.starts(habitID: $0.id) }
        }
        return History(habits: all, entries: entries, starts: starts, today: today)
    }

    /// `nil` if it can't be read.
    func export() -> HabitExport? {
        try? HabitExport(repository, today: today)
    }

    /// Whether somebody who was here on `last` has been away since: at least two
    /// days went by on which something was planned and nothing was done. One day is
    /// just a day.
    func hasBeenAway(since last: LocalDay?) -> Bool {
        guard let last, easiestHabit != nil else { return false }
        var quiet = 0
        for offset in 1...Self.memory {
            let day = today.adding(days: -offset)
            if day <= last || all.contains(where: { value($0, on: day) > 0 }) { break }
            if all.contains(where: { $0.isScheduled(on: day) }) { quiet += 1 }
        }
        return quiet >= 2 && !habits.contains { value($0) > 0 }
    }

    /// Call when the app comes back; the day may have changed meanwhile.
    func refresh(today: LocalDay = LocalDay(.now)) {
        // The time ran on while the app was away.
        tick()
        guard today != self.today else { return }
        clock = nil
        self.today = today
        isShowingAll = false
        load()
    }

    func add(
        _ suggestions: [HabitSuggestion], frequency: HabitFrequency = .daily, reminder: TimeOfDay? = nil
    ) {
        attempt {
            for (index, suggestion) in suggestions.enumerated() {
                // A millisecond apart, to keep the order they were chosen in.
                let created = Date.now.addingTimeInterval(Double(index) / 1000)
                try repository.create(suggestion.habit(
                    startingOn: today, createdAt: created, frequency: frequency, reminder: reminder))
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
        guard habits.contains(where: { $0.id == id }) else { return }
        focusID = id
        if !kept.contains(where: { $0.id == id }) { isShowingAll = true }
    }

    func save(_ profile: Profile) {
        attempt { try repository.save(profile) }
        load()
    }

    // MARK: Checking in

    /// - Returns: whether it was saved.
    func checkIn(_ energy: Energy) -> Bool {
        guard attempt({ try repository.save(CheckIn(day: today, energy: energy)) }) else { return false }
        self.energy = energy
        isShowingAll = false
        focusID = nil
        chooseFocus()
        return true
    }

    func showAll() { isShowingAll = true }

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

    // MARK: Keeping time

    func startClock(for habit: Habit, at now: Date = .now) {
        clock = MinuteClock(habitID: habit.id, since: now, limit: max(habit.goal.target - value(habit), 0))
    }

    func stopClock() {
        tick()
        clock = nil
    }

    /// Adds the minutes that have passed. Stops at the goal, or after a few hours,
    /// in case it was forgotten.
    func tick(at now: Date = .now) {
        guard var running = clock else { return }
        guard let habit = habits.first(where: { $0.id == running.habitID }) else { return clock = nil }
        let minutes = running.take(until: now)
        clock = running.isOver ? nil : running
        if minutes > 0 { change(habit, by: minutes) }
    }

    private func change(_ habit: Habit, by amount: Int) {
        var new = max(value(habit) + amount, 0)
        if case .once = habit.goal { new = min(new, 1) }
        attempt {
            try repository.log(habitID: habit.id, on: today, value: new)
            values[habit.id, default: [:]][today] = new
            try loadRewards()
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

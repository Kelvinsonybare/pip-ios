import Foundation
import SwiftData
import Testing
@testable import Pip

struct HabitDraftTests {
    private let monday = LocalDay("2026-01-05")!

    @Test func needsOnlyAName() throws {
        var draft = HabitDraft()
        #expect(draft.habit(today: monday) == nil)
        draft.name = "   "
        #expect(draft.habit(today: monday) == nil)
        draft.name = " Vitamins "
        let habit = try #require(draft.habit(today: monday))
        #expect(habit.name == "Vitamins")
        #expect(habit.goal == .once)
        #expect(habit.frequency == .daily)
        #expect(habit.reminderTime == nil)
        #expect(habit.startDate == monday)
    }

    @Test func changingNothingKeepsEverything() {
        let habit = Habit(
            name: "Run", details: "Slowly", category: "My own category", icon: "🏃",
            goal: .amount(37, unit: "Laps"), frequency: .weeklyTarget(3), reminderTime: "07:05",
            startDate: monday, isActive: false)
        #expect(HabitDraft(habit).habit(today: monday.adding(days: 9)) == habit)
    }

    @Test func aCustomUnitNeedsAName() {
        var draft = HabitDraft()
        draft.name = "Practise"
        draft.choose(.custom)
        #expect(draft.habit(today: monday) == nil)
        draft.customUnit = "Songs"
        #expect(draft.habit(today: monday)?.goal == .amount(1, unit: "Songs"))
        draft.customUnit = String(repeating: "👨‍👩‍👧", count: 30)
        #expect(draft.habit(today: monday) != nil, "cut to what the database takes")
    }

    @Test func goalsMoveInSensibleStepsAndStayPossible() {
        var draft = HabitDraft()
        draft.raiseTarget()
        #expect(draft.target == 1)
        #expect(!draft.canRaise, "once is once")

        draft.choose(.unit("Steps"))
        #expect(draft.target == 3_000)
        draft.raiseTarget()
        #expect(draft.target == 3_500)
        for _ in 0..<200 { draft.lowerTarget() }
        #expect(draft.target == 1)
        for _ in 0..<200 { draft.raiseTarget() }
        #expect(!draft.canRaise)
    }

    @Test func atLeastOneDayStays() {
        var draft = HabitDraft()
        for day in Weekday.allCases { draft.toggle(day) }
        #expect(draft.frequency == .weekdays([.sunday]))
        for day in Weekday.allCases.dropLast() { draft.toggle(day) }
        #expect(draft.frequency == .daily)
    }
}

struct FirstStepDraftTests {
    @Test func isLeftToPipUntilItIsWritten() {
        var draft = HabitDraft()
        draft.name = "Read"
        #expect(draft.suggestedFirstStep == "Read one page")
        #expect(draft.chosenFirstStep == nil)
        draft.firstStep = "  "
        #expect(draft.chosenFirstStep == nil)
        draft.firstStep = " Open the book "
        #expect(draft.chosenFirstStep == "Open the book")
        draft.firstStep = String(repeating: "a", count: 200)
        #expect(draft.firstStep.count == 60)
    }
}

@MainActor
struct DayModelTests {
    private let model: DayModel
    private let monday = LocalDay("2026-01-05")!

    init() throws {
        let context = ModelContext(try PipModelContainer.make(.memory))
        model = DayModel(repository: LocalHabitRepository(context: context, events: AppEventBus()), today: monday)
    }

    @Test func habitsForOtherDaysAreKeptButNotShownToday() {
        let today = Habit(name: "Read", category: "Learning", icon: "📖", startDate: monday)
        var other = Habit(
            name: "Swim", category: "Fitness", icon: "🏊", frequency: .weekdays([.sunday]), startDate: monday)
        #expect(model.save(today))
        #expect(model.save(other))
        #expect(model.habits == [today])
        #expect(model.all.count == 2)
        #expect(model.focus == today)

        other.frequency = .daily
        #expect(model.save(other))
        #expect(model.focus == other)
        #expect(model.delete(other))
        #expect(model.all == [today])
        #expect(model.focus == today)
    }

    @Test func pausingTheOnlyHabitLeavesAnEmptyDay() {
        var habit = Habit(name: "Read", category: "Learning", icon: "📖", startDate: monday)
        #expect(model.save(habit))
        habit.isActive = false
        #expect(model.save(habit))
        #expect(model.focus == nil)
        #expect(model.habits.isEmpty)
        #expect(model.all == [habit])
    }

    @Test func aFailedSaveSaysSo() {
        #expect(!model.save(Habit(name: "", category: "Learning", icon: "📖", startDate: monday)))
        #expect(model.saveFailed)
    }
}

struct ReminderPlanTests {
    private let monday = LocalDay("2026-01-05")!
    private let morning = TimeOfDay(hour: 8, minute: 0)

    private func habit(_ name: String, at time: String?, _ frequency: HabitFrequency = .daily) -> Habit {
        Habit(name: name, category: "Learning", icon: "📖", frequency: frequency, reminderTime: time, startDate: monday)
    }

    private func plans(_ habits: [Habit], done: Set<UUID> = []) -> [ReminderPlan] {
        ReminderPlan.upcoming(for: habits, done: done, today: monday, now: morning)
    }

    @Test func comesOnlyOnItsDaysAndNeverInThePast() {
        let plans = plans([
            habit("Late", at: "20:30", .weekdays([.monday, .wednesday])), habit("Early", at: "07:00", .weekdays([.monday])),
            habit("Silent", at: nil),
        ])
        #expect(plans.prefix(3).map(\.day) == [monday, monday.adding(days: 2), monday.adding(days: 7)])
        #expect(plans.prefix(3).map(\.title) == ["Late", "Late", "Early"])
    }

    @Test func leavesFinishedAndPausedHabitsAlone() {
        let done = habit("Read", at: "20:30")
        var paused = habit("Walk", at: "20:30")
        paused.isActive = false
        #expect(plans([done, paused], done: [done.id]).first?.day == monday.adding(days: 1))
        #expect(plans([paused]).isEmpty)
    }

    @Test func habitsAtTheSameTimeShareOne() {
        let habits = [habit("Read", at: "20:30"), habit("Walk", at: "20:30")]
        let first = plans(habits)[0]
        #expect(first.habitIDs == habits.map(\.id))
        #expect(first.title.contains("Read") && first.title.contains("Walk"))
    }

    @Test func fitsInWhatIOSKeeps() {
        let plans = plans((9...21).map { habit("Habit \($0)", at: TimeOfDay(hour: $0, minute: 0).description) })
        #expect(plans.count == ReminderPlan.limit)
        #expect(Set(plans.map(\.id)).count == plans.count)
        #expect(plans.map(\.day) == plans.map(\.day).sorted(), "the soonest ones")
    }
}

@MainActor
struct RemindersTests {
    private let habits: LocalHabitRepository
    private let center = DemoReminderCenter()
    private let preferences = Preferences(defaults: nil)
    private let reminders: Reminders
    private let today = LocalDay("2026-01-05")!

    init() throws {
        let events = AppEventBus()
        habits = LocalHabitRepository(context: ModelContext(try PipModelContainer.make(.memory)), events: events)
        // Noon, wherever the test runs.
        let noon = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 12))!
        reminders = Reminders(habits: habits, events: events, center: center, preferences: preferences, now: { noon })
    }

    private func settle() async throws {
        // The event has to arrive first.
        try await Task.sleep(for: .milliseconds(50))
        await reminders.settle()
    }

    @Test func followTheHabits() async throws {
        var habit = Habit(name: "Read", category: "Learning", icon: "📖", startDate: today)
        try habits.create(habit)
        try await settle()
        #expect(center.timesAsked == 0, "nothing to be reminded of")

        habit.reminderTime = "20:30"
        try habits.update(habit)
        try await settle()
        #expect(center.timesAsked == 1)
        #expect(center.plans.first?.day == today)

        try habits.log(habitID: habit.id, on: today, value: 1)
        try await settle()
        #expect(center.plans.first?.day == today.adding(days: 1), "already done today")
        try habits.log(habitID: habit.id, on: today, value: 0)
        try await settle()
        #expect(center.plans.first?.day == today)

        try habits.delete(habitID: habit.id)
        try await settle()
        #expect(center.plans.isEmpty)
        #expect(center.timesAsked == 1)
    }

    @Test func canBeTurnedOffWithoutLosingTheirTimes() async throws {
        try habits.create(Habit(name: "Read", category: "Learning", icon: "📖", reminderTime: "20:30", startDate: today))
        try await settle()
        let plans = center.plans
        #expect(!plans.isEmpty)

        preferences.isReminding = false
        reminders.refresh()
        await reminders.settle()
        #expect(center.plans.isEmpty)
        #expect(try habits.habits().first?.reminderTime == "20:30")

        preferences.isReminding = true
        reminders.refresh()
        await reminders.settle()
        #expect(center.plans == plans)
    }

    @Test func staySilentWhenNotAllowed() async throws {
        center.answer = .denied
        try habits.create(Habit(name: "Read", category: "Learning", icon: "📖", reminderTime: "20:30", startDate: today))
        try await settle()
        #expect(reminders.isDenied)
        #expect(center.plans.isEmpty)

        // Turned on in Settings.
        center.current = .allowed
        reminders.refresh()
        await reminders.settle()
        #expect(!reminders.isDenied)
        #expect(!center.plans.isEmpty)
    }
}

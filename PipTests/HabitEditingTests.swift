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
        for day in Weekday.allCases { draft.frequency.toggle(day) }
        #expect(draft.frequency == .weekdays([.sunday]))
        for day in Weekday.allCases.dropLast() { draft.frequency.toggle(day) }
        #expect(draft.frequency == .daily)
    }
}

struct HabitExtrasDraftTests {
    private let monday = LocalDay("2026-01-05")!

    @Test func colourAndIconGoWithTheCategoryUntilTheyAreChosen() throws {
        var draft = HabitDraft()
        draft.name = "Swim"
        draft.category = "Fitness"
        var habit = try #require(draft.habit(today: monday))
        #expect(habit.color == nil && habit.theme == .slate && habit.icon == "🏃")
        draft.color = .green
        draft.icon = "🏊"
        habit = try #require(draft.habit(today: monday))
        #expect(habit.theme == .green && habit.icon == "🏊")
        // A category of their own.
        draft.category = "  Water sports "
        #expect(draft.habit(today: monday)?.category == "Water sports")
        draft.category = " "
        #expect(draft.habit(today: monday) == nil)
    }

    @Test func aNoteAndALaterStart() throws {
        var draft = HabitDraft()
        draft.name = "Swim"
        draft.note = "  "
        draft.startDate = monday.adding(days: 7)
        #expect(draft.habit(today: monday)?.details == nil)
        draft.note = " Goggles! "
        let habit = try #require(draft.habit(today: monday))
        #expect(habit.details == "Goggles!")
        #expect(!habit.isScheduled(on: monday) && habit.isScheduled(on: monday.adding(days: 7)))
    }

    @Test func timesAWeekStayPossible() {
        var draft = HabitDraft()
        #expect(draft.timesAWeek == nil)
        draft.timesAWeek = 9
        #expect(draft.frequency == .weeklyTarget(7))
        draft.timesAWeek = 0
        #expect(draft.frequency == .weeklyTarget(1))
        draft.timesAWeek = nil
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

    @Test func enoughForThisWeekLeavesTheDayFree() {
        let swim = Habit(
            name: "Swim", category: "Fitness", icon: "🏊", frequency: .weeklyTarget(2), startDate: monday)
        #expect(model.save(swim))
        model.addStep(to: swim)
        model.refresh(today: monday.adding(days: 1))
        #expect(model.habits == [swim], "one more this week")
        model.addStep(to: swim)
        #expect(model.isDayDone, "stays in view while it is ticked off")
        model.refresh(today: monday.adding(days: 2))
        #expect(model.habits.isEmpty)
        model.refresh(today: monday.adding(days: 7))
        #expect(model.habits == [swim], "a new week")
    }

    @Test func aClockAddsTheMinutesThatPassed() {
        let sit = Habit(name: "Sit", category: "Mindfulness", icon: "🧘", goal: .amount(5, unit: "Minutes"), startDate: monday)
        #expect(model.save(sit))
        let now = Date.now
        model.startClock(for: sit, at: now)
        model.tick(at: now.addingTimeInterval(59))
        #expect(model.value(sit) == 0)
        model.tick(at: now.addingTimeInterval(130))
        #expect(model.value(sit) == 2)
        #expect(model.clock?.seconds(at: now.addingTimeInterval(130)) == 10)
        // The app was away for long: it stops at the goal.
        model.tick(at: now.addingTimeInterval(4_000))
        #expect(model.value(sit) == 5)
        #expect(model.clock == nil)
    }

    @Test func pointsShowUpAtOnce() {
        let read = Habit(name: "Read", category: "Learning", icon: "📖", startDate: monday)
        #expect(model.save(read))
        model.addStep(to: read)
        #expect(model.points == 30 && model.badges == [.firstStep])
        model.removeStep(from: read)
        #expect(model.points == 20 && model.badges == [.firstStep], "a badge stays")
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
        #expect(plans.prefix(3).map(\.title) == ["📖 Late", "📖 Late", "📖 Early"])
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

    @Test func waitsForTheNextWeekOnceThisOneIsDone() {
        let swim = habit("Swim", at: "20:30", .weeklyTarget(2))
        let plans = ReminderPlan.upcoming(for: [swim], done: [], doneForWeek: [swim.id], today: monday, now: morning)
        #expect(plans.first?.day == monday.adding(days: 7))
    }

    @Test func onlyMentionsWhatWasDone() {
        #expect(ReminderPlan.summary(doneToday: 0, today: monday, now: morning) == nil)
        #expect(ReminderPlan.summary(doneToday: 2, today: monday, now: morning)?.day == monday)
        #expect(ReminderPlan.summary(doneToday: 2, today: monday, now: TimeOfDay(hour: 22, minute: 0)) == nil)
        #expect(ReminderPlan.week(doneThisWeek: 2, today: monday, now: morning) == nil)
        let sunday = monday.adding(days: 6)
        #expect(ReminderPlan.week(doneThisWeek: 5, today: monday, now: morning)?.day == sunday)
        #expect(ReminderPlan.week(doneThisWeek: 5, today: sunday, now: TimeOfDay(hour: 19, minute: 0)) == nil)
        #expect(ReminderPlan.invitation(today: monday).day == monday.adding(days: 4))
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
        #expect(center.plans.map(\.kind) == [.invitation])
        #expect(try habits.habits().first?.reminderTime == "20:30")

        preferences.isReminding = true
        reminders.refresh()
        await reminders.settle()
        #expect(center.plans == plans)
    }

    @Test func theRestNeedsNoQuestionButTheSummaryDoes() async throws {
        let habit = Habit(name: "Read", category: "Learning", icon: "📖", startDate: today)
        try habits.create(habit)
        for offset in 0..<3 { try habits.log(habitID: habit.id, on: today.adding(days: -offset), value: 1) }
        try await settle()
        #expect(center.timesAsked == 0 && center.plans.isEmpty)

        preferences.isSummingUp = true
        reminders.refresh()
        await reminders.settle()
        #expect(center.timesAsked == 1)
        #expect(center.plans.map(\.kind) == [.summary, .invitation], "too little this week to celebrate")
        preferences.isInviting = false
        reminders.refresh()
        await reminders.settle()
        #expect(center.plans.map(\.kind) == [.summary])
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

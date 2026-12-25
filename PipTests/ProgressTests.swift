import Foundation
import SwiftData
import Testing
@testable import Pip

struct MonthTests {
    @Test func knowsItsDays() {
        let february = Month(LocalDay("2028-02-17")!)
        #expect(february.days.count == 29)
        #expect(february.days.first?.description == "2028-02-01")
        #expect(february.next.first.description == "2028-03-01")
        #expect(Month(LocalDay("2026-01-31")!).previous.days.last?.description == "2025-12-31")
        #expect(Month(LocalDay("2026-01-31")!).next.first.description == "2026-02-01")
    }
}

@MainActor
struct VisitsTests {
    @Test func rememberTheOneBefore() throws {
        let name = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let monday = LocalDay("2026-01-05")!
        #expect(Visits(defaults: defaults).record(monday) == nil)
        #expect(Visits(defaults: defaults).record(monday) == monday)
        #expect(Visits(defaults: defaults).record(monday.adding(days: 9)) == monday)
    }
}

struct HistoryTests {
    private let monday = LocalDay("2026-01-05")!
    private let read: Habit
    private let walk: Habit

    init() {
        read = Habit(
            name: "Read", category: "Learning", icon: "📖", goal: .amount(10, unit: "Pages"), startDate: monday)
        walk = Habit(
            name: "Walk", category: "Fitness", icon: "👟", frequency: .weekdays([.monday]), startDate: monday)
    }

    private func history(_ entries: [(Habit, Int, Int)], after days: Int = 6) -> History {
        History(
            habits: [read, walk],
            entries: entries.map { HabitEntry(habitID: $0.0.id, day: monday.adding(days: $0.1), value: $0.2, loggedAt: .now) },
            starts: [], today: monday.adding(days: days))
    }

    @Test func aDayFillsWithWhatWasPlanned() {
        let history = history([(read, 0, 5), (walk, 0, 1), (read, 1, 10), (walk, 2, 1)])
        #expect(history.share(on: monday) == 0.75)
        #expect(history.share(on: monday, of: read) == 0.5)
        #expect(history.share(on: monday.adding(days: 1)) == 1, "no walk on Tuesdays")
        #expect(history.share(on: monday.adding(days: 2)) == 0.5, "a walk on a day off counts too")
        #expect(history.share(on: monday.adding(days: 3)) == 0)
    }

    @Test func goingPastTheGoalCountsOnce() {
        #expect(history([(read, 1, 30)]).share(on: monday.adding(days: 1)) == 1)
    }

    @Test func countsWhatIsDoneAndNotWhatIsPartlyDone() {
        let history = history([(read, 0, 5), (walk, 0, 1), (read, 1, 10)])
        #expect(history.doneCount(history.week) == 2)
        #expect(history.doneCount(history.week, of: read) == 1)
        #expect(history.firstMonth == Month(monday))
    }

    @Test func startsAreCountedApart() {
        let start = HabitStart(
            id: UUID(), habitID: read.id, kind: .twoMinute, startedAt: monday.date, durationSeconds: 120,
            completedStartAction: true)
        let history = History(habits: [read], entries: [], starts: [start, start], today: monday)
        #expect(history.startCount(history.week) == 2)
        #expect(history.doneCount(history.week) == 0)
        #expect(history.hasStarted(read, on: monday))
        #expect(history.share(on: monday) == 0)
    }

    @Test func comparesOnlyWhenThatIsGoodNews() {
        #expect(history([]).trend() == .fresh)
        #expect(history([(read, 0, 10)]).trend() == .steady, "there was no week before")
        #expect(history([(read, 0, 10), (read, 8, 10), (read, 9, 10)], after: 13).trend() == .more)
        #expect(history([(read, 0, 10), (read, 1, 10), (read, 9, 10)], after: 13).trend() == .steady)
        #expect(history([(read, 0, 10)], after: 13).trend() == .steady)

        let mixed = history([(read, 0, 10), (walk, 0, 1), (walk, 7, 1), (walk, 8, 1), (walk, 9, 1)], after: 13)
        #expect(mixed.trend() == .more)
        #expect(mixed.trend(of: walk) == .more)
        #expect(mixed.trend(of: read) == .steady, "not better for this one")
    }
}

@MainActor
struct LighterDayTests {
    private let repository: LocalHabitRepository
    private let model: DayModel
    private let monday = LocalDay("2026-01-05")!
    private let habits: [Habit]

    init() throws {
        let context = ModelContext(try PipModelContainer.make(.memory))
        repository = LocalHabitRepository(context: context, events: AppEventBus())
        let start = monday
        habits = ["Read", "Walk", "Water"].enumerated().map { index, name in
            Habit(
                name: name, category: "Learning", icon: "📖", startDate: start.adding(days: -10),
                createdAt: Date(timeIntervalSince1970: Double(index)))
        }
        for habit in habits { try repository.create(habit) }
        // Water goes best.
        try repository.log(habitID: habits[2].id, on: monday.adding(days: -4), value: 1)
        model = DayModel(repository: repository, today: monday)
    }

    @Test func keepsWhatGoesBest() {
        #expect(model.kept == habits)
        #expect(model.checkIn(.overwhelmed))
        #expect(model.kept == [habits[2]])
        #expect(model.focus == habits[2])
        #expect(model.isLighter)

        #expect(model.checkIn(.slow))
        #expect(model.kept == [habits[0], habits[2]])
        #expect(model.checkIn(.ready))
        #expect(!model.isLighter)
    }

    @Test func doingItDoesNotBringTheNextOne() {
        #expect(model.checkIn(.overwhelmed))
        model.addStep(to: habits[2])
        #expect(model.kept == [habits[2]])
        #expect(model.doneCount == 1)
    }

    @Test func whatIsDoneAnywayStaysInView() {
        model.addStep(to: habits[0])
        #expect(model.checkIn(.lowMotivation))
        #expect(model.kept == [habits[0], habits[2]])
        #expect(model.focus == habits[2], "the one that is still open")
    }

    @Test func theRestIsNeverFarAway() {
        #expect(model.checkIn(.overwhelmed))
        model.showAll()
        #expect(model.kept == habits)
        #expect(model.checkIn(.overwhelmed))
        // From a reminder, say.
        model.select(habits[1].id)
        #expect(model.focus == habits[1])
        #expect(!model.isLighter)
    }

    @Test func lastsForTheDay() throws {
        #expect(model.checkIn(.overwhelmed))
        #expect(DayModel(repository: repository, today: monday).energy == .overwhelmed)
        model.refresh(today: monday.adding(days: 1))
        #expect(model.energy == nil)
        #expect(model.kept == habits)
    }

    @Test func beingAwayTakesMoreThanADay() throws {
        #expect(model.hasBeenAway(since: monday.adding(days: -4)))
        #expect(model.hasBeenAway(since: monday.adding(days: -3)))
        #expect(!model.hasBeenAway(since: monday.adding(days: -2)))
        #expect(!model.hasBeenAway(since: monday))
        #expect(!model.hasBeenAway(since: nil), "the first time")

        // Busy on another phone.
        try repository.log(habitID: habits[0].id, on: monday.adding(days: -1), value: 1)
        model.load()
        #expect(!model.hasBeenAway(since: monday.adding(days: -9)))
    }

    @Test func daysOffAreNotAnAbsence() throws {
        for habit in habits {
            var habit = habit
            habit.frequency = .weekdays([.monday])
            #expect(model.save(habit))
        }
        #expect(!model.hasBeenAway(since: monday.adding(days: -7)))
        #expect(!model.hasBeenAway(since: monday.adding(days: -9)), "one Monday")
    }
}

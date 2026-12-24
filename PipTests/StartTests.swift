import Foundation
import SwiftData
import Testing
@testable import Pip

struct StartActionTests {
    private func step(_ name: String, _ goal: HabitGoal = .once) -> String {
        StartAction.suggestion(name: name, goal: goal).title
    }

    @Test func fitsWhatTheHabitIsAbout() {
        #expect(step("Read a book") == "Read one page")
        #expect(step("Exercise") == "Move for two minutes")
        #expect(step("Study") == "Open your notes")
        #expect(step("Journal") == "Write one sentence")
        #expect(step("Clean my room") == "Put away three things")
        #expect(step("Meditate") == "Sit quietly for two minutes")
        #expect(step("Spanish", .amount(5, unit: "Pages")) == "Read one page")
        #expect(step("Bread") == "Give it two minutes", "whole words only")
    }

    @Test func isAlwaysSmallerThanTheHabit() {
        #expect(step("Read", .amount(1, unit: "Pages")) == "Read one line")
        for suggestion in HabitSuggestion.all {
            #expect(step(suggestion.name, suggestion.goal) != "Give it two minutes", "\(suggestion.name)")
        }
        #expect(step("Breathe", .amount(2, unit: "Minutes")) == "Take one deep breath")
        #expect(step("Journal", .amount(1, unit: "Sentence")) == "Write one word")
    }

    @Test func fitsInTheDatabase() {
        for suggestion in HabitSuggestion.all {
            let habit = suggestion.habit(startingOn: LocalDay("2026-01-05")!)
            #expect(HabitFirstStep(habitID: habit.id, title: StartAction.of(habit).title).isValid)
        }
        #expect(!HabitFirstStep(habitID: UUID(), title: "  ").isValid)
        #expect(!HabitFirstStep(habitID: UUID(), title: String(repeating: "a", count: 121)).isValid)
    }
}

struct StartTimerTests {
    private let start = Date(timeIntervalSince1970: 1_767_600_000)

    @Test func goesByTheTimeOfDay() {
        let timer = StartTimer(started: start, length: 120)
        #expect(timer.remaining(at: start) == 120)
        #expect(timer.progress(at: start.addingTimeInterval(30)) == 0.25)
        #expect(timer.elapsed(at: start.addingTimeInterval(4_000)) == 120, "the app was in the background")
        #expect(timer.elapsed(at: start.addingTimeInterval(-60)) == 0, "the clock was set back")
    }
}

@MainActor
struct StartingTests {
    private let events = AppEventBus()
    private let repository: LocalHabitRepository
    private let model: DayModel
    private let monday = LocalDay("2026-01-05")!
    private let habit: Habit

    init() throws {
        let context = ModelContext(try PipModelContainer.make(.memory))
        repository = LocalHabitRepository(context: context, events: events)
        model = DayModel(repository: repository, today: monday)
        habit = Habit(name: "Read", category: "Learning", icon: "📖", goal: .amount(10, unit: "Pages"), startDate: monday)
        #expect(model.save(habit))
    }

    @Test func theFirstStepLeavesTheHabitOpen() throws {
        let start = try #require(model.begin(habit, .twoMinute))
        #expect(model.finish(start, seconds: 120, didStep: true))
        #expect(model.value(habit) == 0)
        #expect(!model.isDone(habit))
        let saved = try #require(try repository.starts(habitID: habit.id).first)
        #expect(saved.kind == .twoMinute && saved.completedStartAction && saved.durationSeconds == 120)

        // Only when they say so.
        model.complete(habit)
        #expect(model.value(habit) == 10)
        model.complete(habit)
        #expect(model.value(habit) == 10)
    }

    @Test func completingNeverTakesAnythingAway() {
        for _ in 1...11 { model.addStep(to: habit) }
        model.complete(habit)
        #expect(model.value(habit) == 11)
    }

    @Test func somebodysOwnFirstStepWinsUntilItIsRemoved() throws {
        #expect(model.firstStep(of: habit).title == "Read one page")
        #expect(model.save(habit, firstStep: "Open the book"))
        #expect(model.firstStep(of: habit).title == "Open the book")
        #expect(model.chosenFirstStep(of: habit) == "Open the book")
        #expect(model.save(habit))
        #expect(model.firstStep(of: habit).title == "Read one page")
        #expect(throws: HabitRepositoryError.invalidFirstStep) {
            try repository.setFirstStep(" ", habitID: habit.id)
        }

        #expect(model.save(habit, firstStep: "Open the book"))
        #expect(model.delete(habit))
        #expect(try repository.firstSteps().isEmpty)
    }

    @Test func anUnsavedStartIsNotAStart() {
        #expect(model.delete(habit))
        #expect(model.begin(habit, .twoMinute) == nil)
        #expect(model.saveFailed)
    }
}

@MainActor
struct PipCompanionTests {
    private let habit = Habit(name: "Read", category: "Learning", icon: "📖", startDate: LocalDay("2026-01-05")!)
    private let pip: PipCompanion

    init() {
        let known = habit
        pip = PipCompanion(events: AppEventBus()) { _ in known }
    }

    @Test func cheersForAStartAndForStopping() {
        pip.react(to: .habitStarted(habitID: habit.id, kind: .twoMinute))
        #expect(pip.mood == .starting)
        #expect(pip.line == PipDialogue.starting)
        pip.react(to: .habitStartFinished(habitID: habit.id, completedStartAction: true))
        #expect(pip.mood == .happy)
        #expect(pip.line == PipDialogue.begun)
        pip.react(to: .habitStartFinished(habitID: habit.id, completedStartAction: false))
        #expect(pip.line == PipDialogue.stopped)
    }

    @Test func aCelebrationComesFirst() {
        pip.react(to: .habitCompleted(habitID: habit.id, day: habit.startDate))
        let line = pip.line
        pip.react(to: .habitStarted(habitID: habit.id, kind: .full))
        pip.react(to: .habitStartFinished(habitID: habit.id, completedStartAction: true))
        #expect(pip.mood == .celebrating)
        #expect(pip.line == line)
    }

    @Test func aDeclinedOfferIsForgotten() {
        pip.look(at: habit, isDone: false)
        let invitation = pip.line
        pip.offerStart()
        #expect(pip.line == PipDialogue.offer)
        pip.withdraw()
        pip.look(at: habit, isDone: false)
        #expect(pip.line == invitation)
    }
}

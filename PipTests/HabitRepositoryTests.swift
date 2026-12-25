import Foundation
import SwiftData
import Testing
@testable import Pip

/// Each test gets its own database file, so reopening can be tested for real.
@MainActor
final class HabitRepositoryTests {
    private let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).store")
    private let events = AppEventBus()
    private let container: ModelContainer
    private let repository: LocalHabitRepository
    private let monday = LocalDay("2026-01-05")!

    init() throws {
        container = try PipModelContainer.make(.file(url))
        repository = LocalHabitRepository(context: ModelContext(container), events: events)
    }

    deinit {
        for suffix in ["", "-shm", "-wal"] {
            try? FileManager.default.removeItem(atPath: url.path() + suffix)
        }
    }

    private func makeHabit(_ name: String = "Read") -> Habit {
        Habit(name: name, category: "Learning", icon: "📚", startDate: monday)
    }

    private func queue() throws -> [PendingOperation] {
        try ModelContext(container).fetch(
            FetchDescriptor<PendingOperation>(sortBy: [SortDescriptor(\.sequence)]))
    }

    @Test func dataSurvivesReopening() throws {
        var habit = makeHabit()
        habit.goal = .amount(6, unit: "Glasses")
        habit.frequency = .weekdays([.monday, .friday])
        habit.details = "One page"
        habit.reminderTime = "08:30"
        try repository.create(habit)
        try repository.log(habitID: habit.id, on: monday, value: 2)

        let reopened = LocalHabitRepository(
            context: ModelContext(try PipModelContainer.make(.file(url))), events: AppEventBus())
        #expect(try reopened.habits() == [habit])
        #expect(try reopened.entries(from: monday, through: monday).map(\.value) == [2])
        #expect(try queue().count == 2)
    }

    @Test func startingNeverCompletes() throws {
        let habit = makeHabit()
        try repository.create(habit)
        let start = try repository.start(habitID: habit.id, kind: .twoMinute)
        try repository.finishStart(id: start.id, durationSeconds: 120, completedStartAction: true)

        #expect(try repository.entries(from: monday, through: LocalDay("2100-01-01")!).isEmpty)
        let saved = try #require(try repository.starts(habitID: habit.id).first)
        #expect(saved.completedStartAction)
        #expect(saved.durationSeconds == 120)
        #expect(try queue().map(\.table) == ["habits", "habit_starts"], "one row, however often it changed")
    }

    @Test func aDayHasOneEntryThatCanBeUndoneAndRedone() throws {
        let habit = makeHabit()
        try repository.create(habit)
        for value in [1, 1, 0, 0, 1] {
            try repository.log(habitID: habit.id, on: monday, value: value)
        }

        #expect(try repository.entries(from: monday, through: monday).count == 1)
        #expect(try queue().map(\.kind) == ["insert", "insert"], "only the latest amount is worth sending")
        try repository.log(habitID: habit.id, on: monday, value: 0)
        #expect(try queue().map(\.kind) == ["insert", "delete"], "it may have been sent before")
    }

    @Test func pausingKeepsHistoryButDeletingRemovesIt() throws {
        var habit = makeHabit()
        let other = makeHabit("Walk")
        try repository.create(habit)
        try repository.create(other)
        try repository.log(habitID: habit.id, on: monday, value: 1)
        try repository.log(habitID: other.id, on: monday, value: 1)

        habit.isActive = false
        try repository.update(habit)
        #expect(!habit.isScheduled(on: monday))
        #expect(try repository.entries(from: monday, through: monday).count == 2)

        try repository.delete(habitID: habit.id)
        #expect(try repository.habits().map(\.id) == [other.id])
        #expect(try repository.entries(from: monday, through: monday).map(\.habitID) == [other.id])
    }

    @Test func rejectedChangesLeaveNothingBehind() throws {
        #expect(throws: HabitRepositoryError.invalidHabit) { try repository.create(makeHabit("  ")) }
        #expect(throws: HabitRepositoryError.habitNotFound) {
            try repository.log(habitID: UUID(), on: monday, value: 1)
        }
        #expect(throws: HabitRepositoryError.habitNotFound) { try repository.update(makeHabit()) }
        #expect(try repository.habits().isEmpty)
        #expect(try queue().isEmpty)
    }

    @Test func eventsSayWhenTheGoalIsReachedAndLost() async throws {
        var first = events.events().makeAsyncIterator()
        var second = events.events().makeAsyncIterator()
        var habit = makeHabit()
        habit.goal = .amount(2, unit: "Pages")
        try repository.create(habit)
        for value in [1, 2, 3, 1] {
            try repository.log(habitID: habit.id, on: monday, value: value)
        }

        let expected: [AppEvent] = [
            .habitCreated(habitID: habit.id),
            .habitProgressed(habitID: habit.id, day: monday, value: 1),
            .habitCompleted(habitID: habit.id, day: monday),
            .badgeEarned(.firstStep),
            .habitProgressed(habitID: habit.id, day: monday, value: 3),
            .habitCompletionUndone(habitID: habit.id, day: monday),
        ]
        for event in expected {
            #expect(await first.next() == event)
            #expect(await second.next() == event)
        }
    }
}

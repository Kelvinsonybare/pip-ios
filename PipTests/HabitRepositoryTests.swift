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
        container = try PipModelContainer.make(url: url)
        repository = LocalHabitRepository(container: container, events: events)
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
        habit.frequency = .weekdays([.monday, .friday])
        habit.details = "One page"
        habit.reminderTime = "08:30"
        try repository.create(habit)
        let completion = try repository.complete(habitID: habit.id, on: monday)

        let reopened = LocalHabitRepository(
            container: try PipModelContainer.make(url: url), events: AppEventBus())
        #expect(try reopened.habits() == [habit])
        #expect(try reopened.completions(from: monday, through: monday) == [completion])
        #expect(try queue().count == 2)
    }

    @Test func startingNeverCompletes() throws {
        let habit = makeHabit()
        try repository.create(habit)
        let start = try repository.start(habitID: habit.id, kind: .twoMinute)
        try repository.finishStart(id: start.id, durationSeconds: 120, completedStartAction: true)

        #expect(try repository.completions(from: monday, through: LocalDay("2100-01-01")!).isEmpty)
        let saved = try #require(try repository.starts(habitID: habit.id).first)
        #expect(saved.completedStartAction)
        #expect(saved.durationSeconds == 120)
        #expect(try queue().map(\.kind) == ["insert", "insert", "update"])
    }

    @Test func completingTwiceIsHarmless() throws {
        let habit = makeHabit()
        try repository.create(habit)
        let first = try repository.complete(habitID: habit.id, on: monday)
        let second = try repository.complete(habitID: habit.id, on: monday)

        #expect(first == second)
        #expect(try queue().count == 2)
    }

    @Test func completionCanBeUndoneAndRedone() throws {
        let habit = makeHabit()
        try repository.create(habit)
        let first = try repository.complete(habitID: habit.id, on: monday)
        try repository.undoCompletion(habitID: habit.id, on: monday)
        #expect(try repository.completions(from: monday, through: monday).isEmpty)

        let second = try repository.complete(habitID: habit.id, on: monday)
        #expect(try repository.completions(from: monday, through: monday) == [second])

        let queue = try queue()
        #expect(queue.map(\.kind) == ["insert", "insert", "delete", "insert"])
        #expect(queue.map(\.rowID) == [habit.id, first.id, first.id, second.id])
    }

    @Test func pausingKeepsHistoryButDeletingRemovesIt() throws {
        var habit = makeHabit()
        let other = makeHabit("Walk")
        try repository.create(habit)
        try repository.create(other)
        try repository.complete(habitID: habit.id, on: monday)
        let kept = try repository.complete(habitID: other.id, on: monday)

        habit.isActive = false
        try repository.update(habit)
        #expect(!habit.isScheduled(on: monday))
        #expect(try repository.completions(from: monday, through: monday).count == 2)

        try repository.delete(habitID: habit.id)
        #expect(try repository.habits().map(\.id) == [other.id])
        #expect(try repository.completions(from: monday, through: monday) == [kept])
    }

    @Test func rejectedChangesLeaveNothingBehind() throws {
        #expect(throws: HabitRepositoryError.invalidHabit) { try repository.create(makeHabit("  ")) }
        #expect(throws: HabitRepositoryError.habitNotFound) {
            try repository.complete(habitID: UUID(), on: monday)
        }
        #expect(throws: HabitRepositoryError.habitNotFound) { try repository.update(makeHabit()) }
        #expect(try repository.habits().isEmpty)
        #expect(try queue().isEmpty)
    }

    @Test func queuedHabitMatchesTheDatabaseColumns() throws {
        var habit = makeHabit()
        habit.frequency = .weeklyTarget(3)
        try repository.create(habit)

        let payload = try #require(try queue().first?.payload)
        let row = try #require(try JSONSerialization.jsonObject(with: payload) as? [String: Any])
        #expect(Set(row.keys) == [
            "id", "name", "description", "category", "icon", "frequency_type",
            "frequency_config", "reminder_time", "start_date", "is_active", "created_at",
        ])
        #expect(row["description"] is NSNull)
        #expect(row["start_date"] as? String == "2026-01-05")
        #expect(row["frequency_type"] as? String == "weekly_target")
        #expect(row["frequency_config"] as? [String: Int] == ["times_per_week": 3])
    }

    @Test func eventsReachEverySubscriberAfterSaving() async throws {
        var first = events.events().makeAsyncIterator()
        var second = events.events().makeAsyncIterator()
        let habit = makeHabit()
        try repository.create(habit)
        try repository.complete(habitID: habit.id, on: monday)

        let expected: [AppEvent] = [
            .habitCreated(habitID: habit.id), .habitCompleted(habitID: habit.id, day: monday),
        ]
        #expect([await first.next(), await first.next()] == expected)
        #expect([await second.next(), await second.next()] == expected)
    }
}

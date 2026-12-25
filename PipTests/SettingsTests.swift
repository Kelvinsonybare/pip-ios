import Foundation
import SwiftData
import Testing
@testable import Pip

@MainActor
struct PreferencesTests {
    @Test func areRemembered() throws {
        let name = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let new = Preferences(defaults: defaults)
        #expect(new.appearance == .automatic && new.isAnimated && new.isReminding)
        new.appearance = .dark
        new.isAnimated = false
        new.isReminding = false

        let later = Preferences(defaults: defaults)
        #expect(later.appearance == .dark && !later.isAnimated && !later.isReminding)
    }
}

@MainActor
struct HabitExportTests {
    @Test func holdsEverything() throws {
        let repository = LocalHabitRepository(
            context: ModelContext(try PipModelContainer.make(.memory)), events: AppEventBus())
        let monday = LocalDay("2026-01-05")!
        let habit = Habit(
            name: "Read", details: "In bed", category: "Learning", icon: "📖", goal: .amount(10, unit: "Pages"),
            frequency: .weekdays([.monday, .friday]), reminderTime: "20:30", startDate: monday, isActive: false)
        try repository.create(habit)
        try repository.log(habitID: habit.id, on: monday.adding(days: 4), value: 10)
        try repository.log(habitID: habit.id, on: monday, value: 4)
        try repository.setFirstStep("Open the book", habitID: habit.id)
        let start = try repository.start(habitID: habit.id, kind: .twoMinute)
        try repository.finishStart(id: start.id, durationSeconds: 120, completedStartAction: true)
        try repository.save(CheckIn(day: monday, energy: .slow))

        let export = try HabitExport(repository, today: monday.adding(days: 9))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let read = try decoder.decode(HabitExport.self, from: export.json())
        #expect(read.exported == monday.adding(days: 9))
        #expect(read.checkIns == [.init(day: monday, answer: .slow)])
        let item = try #require(read.habits.first)
        #expect(read.habits.count == 1)
        #expect(item.name == "Read" && item.notes == "In bed" && item.category == "Learning")
        #expect(item.goal == 10 && item.unit == "Pages" && item.reminder == "20:30")
        #expect(item.firstStep == "Open the book" && item.isPaused && item.since == monday)
        #expect(item.done == [.init(day: monday, amount: 4), .init(day: monday.adding(days: 4), amount: 10)])
        #expect(item.started.map(\.seconds) == [120])
        #expect(item.started.map(\.didFirstStep) == [true])
    }
}

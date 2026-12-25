import Foundation
import SwiftData
import Testing
@testable import Pip

/// The database has the same rules, and tests of its own for them.
@MainActor
struct RewardTests {
    private let habits: LocalHabitRepository
    private let monday = LocalDay("2026-01-05")!

    init() throws {
        habits = LocalHabitRepository(
            context: ModelContext(try PipModelContainer.make(.memory)), events: AppEventBus())
    }

    private func make(_ frequency: HabitFrequency = .daily) throws -> Habit {
        let habit = Habit(
            name: "Read", category: "Learning", icon: "📖", goal: .amount(2, unit: "Pages"), frequency: frequency,
            startDate: monday)
        try habits.create(habit)
        return habit
    }

    private var badges: Set<Badge> { get throws { Set(try habits.rewards().compactMap(\.kind.badge)) } }
    private var points: Int { get throws { try habits.rewards().reduce(0) { $0 + $1.points } } }

    @Test func onlyAFinishedHabitCounts() throws {
        let habit = try make()
        try habits.log(habitID: habit.id, on: monday, value: 1)
        #expect(try points == 0)
        try habits.log(habitID: habit.id, on: monday, value: 2)
        try habits.log(habitID: habit.id, on: monday, value: 5)
        #expect(try points == 30, "ten, and twenty for the first badge")
        try habits.log(habitID: habit.id, on: monday, value: 1)
        #expect(try points == 20)
        try habits.log(habitID: habit.id, on: monday, value: 2)
        #expect(try points == 30, "never twice")
        try habits.delete(habitID: habit.id)
        #expect(try points == 30, "what was done was done")
    }

    @Test func badgesComeOneByOne() throws {
        let habit = try make(.weekdays([.monday, .tuesday, .wednesday]))
        for offset in 0..<2 { try habits.log(habitID: habit.id, on: monday.adding(days: offset), value: 2) }
        #expect(try badges == [.firstStep])
        try habits.log(habitID: habit.id, on: monday.adding(days: 2), value: 2)
        #expect(try badges == [.firstStep, .gettingStarted, .consistencyClub])
        for offset in 7..<14 { try habits.log(habitID: habit.id, on: monday.adding(days: offset), value: 2) }
        #expect(try badges == Set(Badge.allCases))
        #expect(try points == 10 * 10 + 20 + 20 + 30 + 30)
    }

    @Test func aFirstStepCountsOnceInAWhile() throws {
        let habit = try make()
        for didStep in [false, true, true] {
            let start = try habits.start(habitID: habit.id, kind: .twoMinute)
            try habits.finishStart(id: start.id, durationSeconds: 120, completedStartAction: didStep)
        }
        #expect(try points == 5)
    }

    @Test func aDayHasALimit() throws {
        for _ in 0..<12 { try habits.log(habitID: make().id, on: monday, value: 2) }
        #expect(try habits.rewards().count { $0.kind == .completion } == 10)
    }

    @Test func theProfileIsKept() throws {
        #expect(try habits.profile() == Profile())
        try habits.save(Profile(name: "Ada", coat: .peach))
        #expect(try habits.profile() == Profile(name: "Ada", coat: .peach))
        #expect(throws: HabitRepositoryError.invalidProfile) {
            try habits.save(Profile(name: String(repeating: "a", count: 81)))
        }
    }
}

@MainActor
struct UsageTests {
    private let backend = DemoBackend()
    private let events = AppEventBus()
    private let preferences = Preferences(defaults: nil)
    private let usage: Usage

    init() { usage = Usage(remote: backend, events: events, preferences: preferences, defaults: nil) }

    @Test func nothingIsCountedUntilSomebodySaysSo() async {
        usage.note(.onboardingStarted)
        await usage.send()
        #expect(backend.usage.isEmpty)
    }

    @Test func sharesOnlyWhatHappenedAndForgetsItWhenAsked() async throws {
        preferences.isSharingUsage = true
        events.publish(.habitCompleted(habitID: UUID(), day: LocalDay(.now)))
        try await Task.sleep(for: .milliseconds(50))
        usage.note(.progressScreenViewed)
        backend.isOnline = false
        await usage.send()
        backend.isOnline = true
        await usage.send()
        await usage.send()
        #expect(backend.usage.values.first?.map(\.name) == ["habit_completed", "progress_screen_viewed"], "once each")

        preferences.isSharingUsage = false
        usage.stop()
        await usage.send()
        try await Task.sleep(for: .milliseconds(50))
        #expect(backend.usage.isEmpty)
    }

    @Test func countsWhatTheDatabaseKnows() throws {
        let sql = try String(
            contentsOf: URL(filePath: #filePath).deletingLastPathComponent()
                .appending(path: "../supabase/migrations/20261225000003_usage.sql").standardizedFileURL, encoding: .utf8)
        for event in UsageEvent.allCases { #expect(sql.contains("'\(event.rawValue)'")) }
    }
}

struct SuggestionTests {
    @Test func suitWhatSomebodyWants() {
        #expect(HabitSuggestion.suiting([]).prefix(6).map(\.name) == HabitSuggestion.classics.map(\.name))
        for aim in Aim.allCases {
            let first = HabitSuggestion.suiting([aim])
            #expect(aim.categories.contains(first[0].category))
            #expect(first.count == HabitSuggestion.all.count)
        }
        #expect(Set(HabitSuggestion.all.map(\.name)).count == HabitSuggestion.all.count)
    }
}

struct InsightTests {
    private let monday = LocalDay("2026-01-05")!

    @Test func onlyOnceThereIsEnoughToTell() {
        let habit = Habit(name: "Read", category: "Learning", icon: "📖", startDate: monday)
        func history(weeks: Int) -> History {
            let days = (0..<weeks).flatMap { [monday.adding(days: $0 * 7), monday.adding(days: $0 * 7 + ($0 % 5) + 1)] }
            return History(
                habits: [habit],
                entries: days.map { HabitEntry(habitID: habit.id, day: $0, value: 1, loggedAt: $0.date) },
                starts: days.prefix(3).map {
                    HabitStart(
                        id: UUID(), habitID: habit.id, kind: .twoMinute, startedAt: $0.date, durationSeconds: 120,
                        completedStartAction: true)
                },
                today: monday.adding(days: weeks * 7))
        }
        #expect(history(weeks: 2).insights().isEmpty)
        #expect(history(weeks: 5).insights() == [.startingSmall(3), .weekday(.monday)])
    }
}

import CoreTransferable
import Foundation

/// Everything somebody has put into Pip, as a file that people and programs can read.
struct HabitExport: Codable, Equatable, Sendable {
    struct Item: Codable, Equatable, Sendable {
        struct Day: Codable, Equatable, Sendable {
            let day: LocalDay
            let amount: Int
        }
        struct Start: Codable, Equatable, Sendable {
            let at: Date
            let seconds: Int?
            let didFirstStep: Bool
        }

        let name: String
        let notes: String?
        let category: String
        let goal: Int
        let unit: String?
        let schedule: String
        let reminder: String?
        let firstStep: String?
        let since: LocalDay
        let isPaused: Bool
        let done: [Day]
        let started: [Start]
    }
    struct Day: Codable, Equatable, Sendable {
        let day: LocalDay
        let answer: Energy
    }

    let exported: LocalDay
    let habits: [Item]
    let checkIns: [Day]

    @MainActor
    init(_ repository: any HabitRepository, today: LocalDay) throws {
        let entries = Dictionary(grouping: try repository.entries(from: .distantPast, through: today), by: \.habitID)
        let steps = Dictionary(uniqueKeysWithValues: try repository.firstSteps().map { ($0.habitID, $0.title) })
        exported = today
        habits = try repository.habits().map { habit in
            var unit: String?
            if case .amount(_, let name) = habit.goal { unit = name }
            return Item(
                name: habit.name, notes: habit.details, category: habit.category, goal: habit.goal.target, unit: unit,
                schedule: habit.frequency.summary, reminder: habit.reminderTime, firstStep: steps[habit.id],
                since: habit.startDate, isPaused: !habit.isActive,
                done: (entries[habit.id] ?? []).sorted { $0.day < $1.day }.map { .init(day: $0.day, amount: $0.value) },
                started: try repository.starts(habitID: habit.id).sorted { $0.startedAt < $1.startedAt }.map {
                    .init(at: $0.startedAt, seconds: $0.durationSeconds, didFirstStep: $0.completedStartAction)
                })
        }
        checkIns = try repository.checkIns().map { .init(day: $0.day, answer: $0.energy) }
    }

    func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}

extension HabitExport: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try $0.json() }
            .suggestedFileName("Pip.json")
    }
}

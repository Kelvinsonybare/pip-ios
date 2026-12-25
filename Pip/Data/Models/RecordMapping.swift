import Foundation
import SwiftData

/// A stored row and the model it stands for.
protocol MappedRecord: PersistentModel where ID == UUID {
    associatedtype Value: Equatable, Identifiable where Value.ID == UUID
    init(_ value: Value)
    /// Takes over everything in `value`, including which row it is.
    func write(_ value: Value)
    func read() throws -> Value
}

struct CorruptRecord: Error {
    let id: UUID
}

extension HabitRecord: MappedRecord {
    func write(_ habit: Habit) {
        if id != habit.id { id = habit.id }
        name = habit.name
        details = habit.details
        category = habit.category
        icon = habit.icon
        if case .amount(let target, let unit) = habit.goal {
            self.target = target
            self.unit = unit
        } else {
            target = nil
            unit = nil
        }
        frequencyType = habit.frequency.type
        weekdays = habit.frequency.config.weekdays
        timesPerWeek = habit.frequency.config.timesPerWeek
        reminderTime = habit.reminderTime
        startDate = habit.startDate.description
        isActive = habit.isActive
        createdAt = habit.createdAt
    }

    func read() throws -> Habit { try Habit(record: self) }
}

extension EntryRecord: MappedRecord {
    func write(_ entry: HabitEntry) {
        if id != entry.id { id = entry.id }
        habitID = entry.habitID
        day = entry.day.description
        value = entry.value
        loggedAt = entry.loggedAt
    }

    func read() throws -> HabitEntry { try HabitEntry(record: self) }
}

extension StartRecord: MappedRecord {
    func write(_ start: HabitStart) {
        if id != start.id { id = start.id }
        habitID = start.habitID
        kind = start.kind.rawValue
        startedAt = start.startedAt
        durationSeconds = start.durationSeconds
        completedStartAction = start.completedStartAction
    }

    func read() throws -> HabitStart { try HabitStart(record: self) }
}

extension FirstStepRecord: MappedRecord {
    func write(_ step: HabitFirstStep) {
        if id != step.id { id = step.id }
        habitID = step.habitID
        title = step.title
    }

    func read() throws -> HabitFirstStep { HabitFirstStep(habitID: habitID, title: title) }
}

extension CheckInRecord: MappedRecord {
    func write(_ checkIn: CheckIn) {
        if id != checkIn.id { id = checkIn.id }
        day = checkIn.day.description
        energy = checkIn.energy.rawValue
    }

    func read() throws -> CheckIn {
        guard let day = LocalDay(day), let energy = Energy(rawValue: energy) else { throw CorruptRecord(id: id) }
        return CheckIn(day: day, energy: energy)
    }
}

extension Habit {
    init(record: HabitRecord) throws {
        let config = HabitFrequency.Config(
            weekdays: record.weekdays, timesPerWeek: record.timesPerWeek)
        guard let frequency = HabitFrequency(type: record.frequencyType, config: config),
              let startDate = LocalDay(record.startDate)
        else { throw CorruptRecord(id: record.id) }
        let goal: HabitGoal = if let target = record.target, let unit = record.unit {
            .amount(target, unit: unit)
        } else {
            .once
        }
        self.init(
            id: record.id, name: record.name, details: record.details, category: record.category,
            icon: record.icon, goal: goal, frequency: frequency, reminderTime: record.reminderTime,
            startDate: startDate, isActive: record.isActive, createdAt: record.createdAt)
    }
}

extension HabitEntry {
    init(record: EntryRecord) throws {
        guard let day = LocalDay(record.day) else { throw CorruptRecord(id: record.id) }
        self.init(habitID: record.habitID, day: day, value: record.value, loggedAt: record.loggedAt)
    }
}

extension HabitStart {
    init(record: StartRecord) throws {
        guard let kind = Kind(rawValue: record.kind) else { throw CorruptRecord(id: record.id) }
        self.init(
            id: record.id, habitID: record.habitID, kind: kind, startedAt: record.startedAt,
            durationSeconds: record.durationSeconds,
            completedStartAction: record.completedStartAction)
    }
}

import Foundation
import SwiftData

/// Stores habits on the device and queues every change for Supabase.
///
/// Each change and its queued operation are committed in one save; the event is
/// published only afterwards.
@MainActor
final class LocalHabitRepository: HabitRepository {
    private let context: ModelContext
    private let events: AppEventBus
    private let encoder: JSONEncoder

    init(container: ModelContainer, events: AppEventBus) {
        context = ModelContext(container)
        context.autosaveEnabled = false
        self.events = events
        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .sortedKeys
    }

    // MARK: Habits

    func habits() throws -> [Habit] {
        try context.fetch(FetchDescriptor<HabitRecord>(sortBy: [SortDescriptor(\.createdAt)]))
            .map(Habit.init(record:))
    }

    func create(_ habit: Habit) throws {
        guard habit.isValid else { throw HabitRepositoryError.invalidHabit }
        try commit(.habitCreated(habitID: habit.id)) {
            context.insert(HabitRecord(habit))
            try enqueue(.habits, .insert, habit.id, HabitRow(habit: habit))
        }
    }

    func update(_ habit: Habit) throws {
        guard habit.isValid else { throw HabitRepositoryError.invalidHabit }
        let record = try habitRecord(habit.id)
        try commit(.habitUpdated(habitID: habit.id)) {
            record.name = habit.name
            record.details = habit.details
            record.category = habit.category
            record.icon = habit.icon
            record.frequencyType = habit.frequency.type
            record.weekdays = habit.frequency.config.weekdays
            record.timesPerWeek = habit.frequency.config.timesPerWeek
            record.reminderTime = habit.reminderTime
            record.startDate = habit.startDate.description
            record.isActive = habit.isActive
            try enqueue(.habits, .update, habit.id, HabitRow(habit: habit))
        }
    }

    func delete(habitID: UUID) throws {
        let record = try habitRecord(habitID)
        let completions = try context.fetch(
            FetchDescriptor<CompletionRecord>(predicate: #Predicate { $0.habitID == habitID }))
        let starts = try context.fetch(
            FetchDescriptor<StartRecord>(predicate: #Predicate { $0.habitID == habitID }))
        try commit(.habitDeleted(habitID: habitID)) {
            completions.forEach(context.delete)
            starts.forEach(context.delete)
            context.delete(record)
            // The database removes the habit's history along with it.
            try enqueueDelete(.habits, habitID)
        }
    }

    // MARK: Completions

    func completions(from first: LocalDay, through last: LocalDay) throws -> [HabitCompletion] {
        // yyyy-MM-dd sorts the same as text and as dates.
        let (first, last) = (first.description, last.description)
        return try context.fetch(FetchDescriptor<CompletionRecord>(
            predicate: #Predicate { $0.day >= first && $0.day <= last },
            sortBy: [SortDescriptor(\.day), SortDescriptor(\.completedAt)]
        )).map(HabitCompletion.init(record:))
    }

    @discardableResult
    func complete(habitID: UUID, on day: LocalDay) throws -> HabitCompletion {
        _ = try habitRecord(habitID)
        if let existing = try completionRecord(habitID, day) {
            return try HabitCompletion(record: existing)
        }
        let completion = HabitCompletion(id: UUID(), habitID: habitID, day: day, completedAt: .now)
        try commit(.habitCompleted(habitID: habitID, day: day)) {
            context.insert(CompletionRecord(completion))
            try enqueue(.completions, .insert, completion.id, CompletionRow(completion: completion))
        }
        return completion
    }

    func undoCompletion(habitID: UUID, on day: LocalDay) throws {
        guard let record = try completionRecord(habitID, day) else { return }
        try commit(.habitCompletionUndone(habitID: habitID, day: day)) {
            try enqueueDelete(.completions, record.id)
            context.delete(record)
        }
    }

    // MARK: Starts

    func starts(habitID: UUID) throws -> [HabitStart] {
        try context.fetch(FetchDescriptor<StartRecord>(
            predicate: #Predicate { $0.habitID == habitID },
            sortBy: [SortDescriptor(\.startedAt)]
        )).map(HabitStart.init(record:))
    }

    @discardableResult
    func start(habitID: UUID, kind: HabitStart.Kind) throws -> HabitStart {
        _ = try habitRecord(habitID)
        let start = HabitStart(
            id: UUID(), habitID: habitID, kind: kind, startedAt: .now,
            durationSeconds: nil, completedStartAction: false)
        try commit(.habitStarted(habitID: habitID, kind: kind)) {
            context.insert(StartRecord(start))
            try enqueue(.starts, .insert, start.id, StartRow(start: start))
        }
        return start
    }

    func finishStart(id: UUID, durationSeconds: Int?, completedStartAction: Bool) throws {
        guard let record = try context.fetch(
            FetchDescriptor<StartRecord>(predicate: #Predicate { $0.id == id })).first
        else { throw HabitRepositoryError.startNotFound }
        try commit(nil) {
            record.durationSeconds = durationSeconds
            record.completedStartAction = completedStartAction
            try enqueue(.starts, .update, id, StartRow(start: HabitStart(record: record)))
        }
    }

    // MARK: Helpers

    /// Saves everything `changes` did, or none of it.
    private func commit(_ event: AppEvent?, _ changes: () throws -> Void) throws {
        do {
            try changes()
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        if let event { events.publish(event) }
    }

    private func enqueue(
        _ table: SyncTable, _ kind: SyncKind, _ rowID: UUID, _ row: some Encodable
    ) throws {
        context.insert(PendingOperation(
            sequence: try nextSequence(), table: table, kind: kind, rowID: rowID,
            payload: try encoder.encode(row)))
    }

    private func enqueueDelete(_ table: SyncTable, _ rowID: UUID) throws {
        context.insert(PendingOperation(
            sequence: try nextSequence(), table: table, kind: .delete, rowID: rowID, payload: nil))
    }

    private func nextSequence() throws -> Int {
        var newest = FetchDescriptor<PendingOperation>(
            sortBy: [SortDescriptor(\.sequence, order: .reverse)])
        newest.fetchLimit = 1
        return (try context.fetch(newest).first?.sequence ?? 0) + 1
    }

    private func habitRecord(_ id: UUID) throws -> HabitRecord {
        guard let record = try context.fetch(
            FetchDescriptor<HabitRecord>(predicate: #Predicate { $0.id == id })).first
        else { throw HabitRepositoryError.habitNotFound }
        return record
    }

    private func completionRecord(_ habitID: UUID, _ day: LocalDay) throws -> CompletionRecord? {
        let day = day.description
        return try context.fetch(FetchDescriptor<CompletionRecord>(
            predicate: #Predicate { $0.habitID == habitID && $0.day == day })).first
    }
}

// MARK: Records to models

private struct CorruptRecord: Error {
    let id: UUID
}

private extension Habit {
    init(record: HabitRecord) throws {
        let config = HabitFrequency.Config(
            weekdays: record.weekdays, timesPerWeek: record.timesPerWeek)
        guard let frequency = HabitFrequency(type: record.frequencyType, config: config),
              let startDate = LocalDay(record.startDate)
        else { throw CorruptRecord(id: record.id) }
        self.init(
            id: record.id, name: record.name, details: record.details, category: record.category,
            icon: record.icon, frequency: frequency, reminderTime: record.reminderTime,
            startDate: startDate, isActive: record.isActive, createdAt: record.createdAt)
    }
}

private extension HabitCompletion {
    init(record: CompletionRecord) throws {
        guard let day = LocalDay(record.day) else { throw CorruptRecord(id: record.id) }
        self.init(id: record.id, habitID: record.habitID, day: day, completedAt: record.completedAt)
    }
}

private extension HabitStart {
    init(record: StartRecord) throws {
        guard let kind = Kind(rawValue: record.kind) else { throw CorruptRecord(id: record.id) }
        self.init(
            id: record.id, habitID: record.habitID, kind: kind, startedAt: record.startedAt,
            durationSeconds: record.durationSeconds,
            completedStartAction: record.completedStartAction)
    }
}

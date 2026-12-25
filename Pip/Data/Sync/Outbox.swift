import Foundation
import SwiftData

/// Adds to the queue of changes that Supabase still has to hear about. Does not
/// save: the caller saves the change and its queued operation together.
@MainActor
struct Outbox {
    let context: ModelContext

    func add(_ kind: SyncKind, _ habit: Habit) throws {
        try append(.habits, kind, habit.id, of: habit.id, HabitRow(habit: habit))
    }

    func add(_ entry: HabitEntry) throws {
        try append(.entries, .insert, entry.id, of: entry.habitID, EntryRow(entry: entry))
    }

    func add(_ start: HabitStart) throws {
        try append(.starts, .insert, start.id, of: start.habitID, StartRow(start: start))
    }

    func add(_ step: HabitFirstStep) throws {
        try append(.firstSteps, .insert, step.id, of: step.habitID, FirstStepRow(step: step))
    }

    /// Belongs to no habit, so it stands for itself.
    func add(_ checkIn: CheckIn) throws {
        try append(.checkIns, .insert, checkIn.id, of: checkIn.id, CheckInRow(checkIn: checkIn))
    }

    /// The row is there from the start; the account's owner decides which it is.
    func add(_ profile: Profile) throws {
        try append(.profiles, .update, profile.id, of: profile.id, ProfileRow(profile: profile))
    }

    func addDeletion(_ table: SyncTable, _ rowID: UUID, of habitID: UUID) throws {
        try append(table, .delete, rowID, of: habitID, nil as HabitRow?)
    }

    private func append(
        _ table: SyncTable, _ kind: SyncKind, _ rowID: UUID, of habitID: UUID, _ row: (some Encodable)?
    ) throws {
        var newest = FetchDescriptor<PendingOperation>(sortBy: [SortDescriptor(\.sequence, order: .reverse)])
        newest.fetchLimit = 1
        let sequence = (try context.fetch(newest).first?.sequence ?? 0) + 1

        // Only the latest amount for a day matters. Habits keep every step, because
        // the rows of a habit can only be sent after the habit itself.
        if table != .habits {
            let superseded = try context.fetch(
                FetchDescriptor<PendingOperation>(predicate: #Predicate { $0.rowID == rowID }))
            superseded.forEach(context.delete)
        }
        context.insert(PendingOperation(
            sequence: sequence, table: table, kind: kind, rowID: rowID, habitID: habitID,
            payload: try row.map(SyncJSON.encoder.encode)))
    }
}

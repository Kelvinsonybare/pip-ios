import Foundation
import SwiftData

/// The device's side of syncing: what is still to be sent, and taking over what
/// the server has.
@MainActor
final class SyncStore {
    private let context: ModelContext
    private let outbox: Outbox

    init(context: ModelContext) {
        self.context = context
        outbox = Outbox(context: context)
    }

    // MARK: Sending

    func pendingCount() throws -> Int {
        try context.fetchCount(FetchDescriptor<PendingOperation>())
    }

    /// The next changes that can go in one request, oldest first.
    /// - Parameter blocked: rows the server refused; nothing about them, or
    ///   belonging to them, is returned.
    func nextBatch(skipping blocked: Set<UUID>, limit: Int = 200) throws -> [PendingChange] {
        var batch: [PendingChange] = []
        for change in try pending() where !blocked.contains(change.rowID) && !blocked.contains(change.habitID) {
            if let first = batch.first {
                guard first.kind == .insert, change.kind == .insert, change.table == first.table,
                      batch.count < limit else { break }
            }
            batch.append(change)
        }
        return batch
    }

    func finish(_ changes: [PendingChange]) throws {
        try commit { try operations(changes.map(\.id)).forEach(context.delete) }
    }

    func markFailed(_ change: PendingChange, _ message: String) throws {
        try commit {
            for operation in try operations([change.id]) {
                operation.attempts += 1
                operation.lastError = message
            }
        }
    }

    private func operations(_ ids: [UUID]) throws -> [PendingOperation] {
        try context.fetch(FetchDescriptor<PendingOperation>(predicate: #Predicate { ids.contains($0.id) }))
    }

    private func pending() throws -> [PendingChange] {
        try context.fetch(FetchDescriptor<PendingOperation>(sortBy: [SortDescriptor(\.sequence)])).map {
            guard let table = SyncTable(rawValue: $0.table), let kind = SyncKind(rawValue: $0.kind) else {
                throw CorruptRecord(id: $0.id)
            }
            return PendingChange(
                id: $0.id, table: table, kind: kind, rowID: $0.rowID,
                habitID: $0.habitID ?? $0.rowID, payload: $0.payload)
        }
    }

    // MARK: Whose habits these are

    /// `nil` until somebody has signed in.
    func owner() throws -> UUID? {
        try context.fetch(FetchDescriptor<AccountRecord>()).first?.userID
    }

    /// Adds the habits made before signing in to the account.
    ///
    /// Someone who starts over on a new phone and then signs in usually picks the
    /// same habits again. Those are joined with the ones they already had.
    func adopt(for userID: UUID, joining data: AccountData) throws {
        try commit {
            let habits = try context.fetch(FetchDescriptor<HabitRecord>())
            let localIDs = Set(habits.map(\.id))
            var candidates = data.habits.map(\.habit).filter { !localIDs.contains($0.id) }
            var replaced: [PendingOperation] = []
            for record in habits {
                let local = try record.read()
                guard let index = candidates.firstIndex(where: { $0.isSameHabit(as: local) }) else { continue }
                replaced += try operations(of: record.id)
                let habit = candidates.remove(at: index)
                try join(
                    record, to: habit, data.completions.map(\.entry),
                    hasFirstStep: data.firstSteps.contains { $0.step.habitID == habit.id })
            }
            // Only now, so that no new operation reuses the number of an old one.
            replaced.forEach(context.delete)
            context.insert(AccountRecord(userID: userID))
            _ = try merge(data)
        }
    }

    private func join(
        _ record: HabitRecord, to remote: Habit, _ remoteEntries: [HabitEntry], hasFirstStep: Bool
    ) throws {
        let oldID = record.id
        record.write(remote)
        let known = Dictionary(remoteEntries.map { ($0.id, $0.value) }, uniquingKeysWith: max)
        for entry in try context.fetch(
            FetchDescriptor<EntryRecord>(predicate: #Predicate { $0.habitID == oldID })) {
            let old = try entry.read()
            let new = HabitEntry(habitID: remote.id, day: old.day, value: old.value, loggedAt: old.loggedAt)
            // Both kept count of the same day: the higher count includes the other.
            if let value = known[new.id], value >= new.value {
                context.delete(entry)
            } else {
                entry.write(new)
                try outbox.add(new)
            }
        }
        for start in try context.fetch(
            FetchDescriptor<StartRecord>(predicate: #Predicate { $0.habitID == oldID })) {
            let old = try start.read()
            let new = HabitStart(
                id: UUID(), habitID: remote.id, kind: old.kind, startedAt: old.startedAt,
                durationSeconds: old.durationSeconds, completedStartAction: old.completedStartAction)
            start.write(new)
            try outbox.add(new)
        }
        for step in try context.fetch(
            FetchDescriptor<FirstStepRecord>(predicate: #Predicate { $0.habitID == oldID })) {
            if hasFirstStep {
                context.delete(step)
            } else {
                let new = HabitFirstStep(habitID: remote.id, title: step.title)
                step.write(new)
                try outbox.add(new)
            }
        }
    }

    private func operations(of habitID: UUID) throws -> [PendingOperation] {
        try context.fetch(FetchDescriptor<PendingOperation>(predicate: #Predicate { $0.habitID == habitID }))
    }

    /// Forgets the account and everything in it. Only on this device.
    func erase() throws {
        try commit {
            for habit in try context.fetch(FetchDescriptor<HabitRecord>()) { context.delete(habit) }
            for entry in try context.fetch(FetchDescriptor<EntryRecord>()) { context.delete(entry) }
            for start in try context.fetch(FetchDescriptor<StartRecord>()) { context.delete(start) }
            for step in try context.fetch(FetchDescriptor<FirstStepRecord>()) { context.delete(step) }
            for checkIn in try context.fetch(FetchDescriptor<CheckInRecord>()) { context.delete(checkIn) }
            for profile in try context.fetch(FetchDescriptor<ProfileRecord>()) { context.delete(profile) }
            for reward in try context.fetch(FetchDescriptor<RewardRecord>()) { context.delete(reward) }
            for operation in try context.fetch(FetchDescriptor<PendingOperation>()) { context.delete(operation) }
            for account in try context.fetch(FetchDescriptor<AccountRecord>()) { context.delete(account) }
        }
    }

    // MARK: Receiving

    /// Makes the device match the server, except for rows with changes the server
    /// has not taken yet. Returns whether anything was different.
    func apply(_ data: AccountData) throws -> Bool {
        try commit { try merge(data) }
    }

    private func merge(_ data: AccountData) throws -> Bool {
        let pending = try pending()
        let unsent = Set(pending.map(\.rowID))
        let deleted = Set(pending.filter { $0.table == .habits && $0.kind == .delete }.map(\.rowID))

        let habitsChanged = try reconcile(HabitRecord.self, with: data.habits.map(\.habit), keeping: unsent)
        // Without its habit an entry means nothing, sent or not.
        let habits = Set(try context.fetch(FetchDescriptor<HabitRecord>()).map(\.id)).subtracting(deleted)
        let entriesChanged = try reconcile(
            EntryRecord.self, with: data.completions.map(\.entry).filter { habits.contains($0.habitID) },
            keeping: unsent, where: { habits.contains($0.habitID) })
        let startsChanged = try reconcile(
            StartRecord.self, with: data.starts.map(\.start).filter { habits.contains($0.habitID) },
            keeping: unsent, where: { habits.contains($0.habitID) })
        let stepsChanged = try reconcile(
            FirstStepRecord.self, with: data.firstSteps.map(\.step).filter { habits.contains($0.habitID) },
            keeping: unsent, where: { habits.contains($0.habitID) })
        let checkInsChanged = try reconcile(
            CheckInRecord.self, with: data.checkIns.map(\.checkIn), keeping: unsent)
        let profileChanged = try reconcile(ProfileRecord.self, with: data.profiles.map(\.profile), keeping: unsent)
        // Until the server knows everything, what was earned here since is not there yet.
        let rewards = data.rewards.compactMap(\.reward).filter { !unsent.contains($0.id) }
        let earnedHere: Set<UUID> = pending.isEmpty ? [] : Set(try context.fetch(FetchDescriptor<RewardRecord>()).map(\.id))
        let rewardsChanged = try reconcile(RewardRecord.self, with: rewards, keeping: earnedHere)
        return habitsChanged || entriesChanged || startsChanged || stepsChanged || checkInsChanged || profileChanged
            || rewardsChanged
    }

    private func reconcile<Record: MappedRecord>(
        _ type: Record.Type, with remote: [Record.Value], keeping unsent: Set<UUID>,
        where belongs: (Record) -> Bool = { _ in true }
    ) throws -> Bool {
        var changed = false
        var missing = Dictionary(remote.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for record in try context.fetch(FetchDescriptor<Record>()) {
            let value = missing.removeValue(forKey: record.id)
            if unsent.contains(record.id) && belongs(record) { continue }
            guard let value else {
                context.delete(record)
                changed = true
                continue
            }
            if try record.read() != value {
                record.write(value)
                changed = true
            }
        }
        // Rows that are unsent and not here were deleted here.
        for value in missing.values where !unsent.contains(value.id) {
            context.insert(Record(value))
            changed = true
        }
        return changed
    }

    /// Saves everything `changes` did, or none of it.
    private func commit<Result>(_ changes: () throws -> Result) throws -> Result {
        do {
            let result = try changes()
            try context.save()
            return result
        } catch {
            context.rollback()
            throw error
        }
    }
}

private extension Habit {
    func isSameHabit(as other: Habit) -> Bool {
        name == other.name && category == other.category && goal == other.goal && frequency == other.frequency
    }
}

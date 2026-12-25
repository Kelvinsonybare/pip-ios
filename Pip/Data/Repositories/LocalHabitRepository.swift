import Foundation
import SwiftData

/// Stores habits on the device and queues every change for Supabase.
///
/// Each change and its queued operation are committed in one save; the event is
/// published only afterwards.
@MainActor
final class LocalHabitRepository: HabitRepository {
    private let context: ModelContext
    private let outbox: Outbox
    private let events: AppEventBus

    /// - Parameter context: shared with `SyncStore`, so that both see each
    ///   other's changes. Must not save by itself.
    init(context: ModelContext, events: AppEventBus) {
        self.context = context
        outbox = Outbox(context: context)
        self.events = events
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
            try outbox.add(.insert, habit)
        }
    }

    func update(_ habit: Habit) throws {
        guard habit.isValid else { throw HabitRepositoryError.invalidHabit }
        let record = try habitRecord(habit.id)
        try commit(.habitUpdated(habitID: habit.id)) {
            record.write(habit)
            try outbox.add(.update, habit)
        }
    }

    func delete(habitID: UUID) throws {
        let record = try habitRecord(habitID)
        let entries = try context.fetch(
            FetchDescriptor<EntryRecord>(predicate: #Predicate { $0.habitID == habitID }))
        let starts = try context.fetch(
            FetchDescriptor<StartRecord>(predicate: #Predicate { $0.habitID == habitID }))
        let step = try firstStepRecord(habitID)
        try commit(.habitDeleted(habitID: habitID)) {
            entries.forEach(context.delete)
            starts.forEach(context.delete)
            if let step { context.delete(step) }
            context.delete(record)
            // The database removes the habit's history along with it.
            try outbox.addDeletion(.habits, habitID, of: habitID)
        }
    }

    // MARK: Entries

    func entries(from first: LocalDay, through last: LocalDay) throws -> [HabitEntry] {
        // yyyy-MM-dd sorts the same as text and as dates.
        let (first, last) = (first.description, last.description)
        return try context.fetch(FetchDescriptor<EntryRecord>(
            predicate: #Predicate { $0.day >= first && $0.day <= last },
            sortBy: [SortDescriptor(\.day), SortDescriptor(\.loggedAt)]
        )).map(HabitEntry.init(record:))
    }

    func log(habitID: UUID, on day: LocalDay, value: Int) throws {
        let habit = try habitRecord(habitID).read()
        let target = habit.goal.target
        let value = max(value, 0)
        let record = try entryRecord(habitID, day)
        let before = record?.value ?? 0
        guard value != before else { return }

        let event: AppEvent = switch (before >= target, value >= target) {
        case (false, true): .habitCompleted(habitID: habitID, day: day)
        case (true, false): .habitCompletionUndone(habitID: habitID, day: day)
        default: .habitProgressed(habitID: habitID, day: day, value: value)
        }
        var badges: [Badge] = []
        try commit(event) {
            let entry = HabitEntry(habitID: habitID, day: day, value: value, loggedAt: .now)
            if let record, value == 0 {
                context.delete(record)
                try outbox.addDeletion(.entries, entry.id, of: habitID)
            } else {
                if let record { record.write(entry) } else { context.insert(EntryRecord(entry)) }
                try outbox.add(entry)
            }
            switch event {
            case .habitCompleted: badges = try reward(entry, of: habit)
            case .habitCompletionUndone: try rewardRecords(entry.id).forEach(context.delete)
            default: break
            }
        }
        for badge in badges { events.publish(.badgeEarned(badge)) }
    }

    // MARK: Starts

    func firstSteps() throws -> [HabitFirstStep] {
        try context.fetch(FetchDescriptor<FirstStepRecord>()).map { try $0.read() }
    }

    func setFirstStep(_ title: String?, habitID: UUID) throws {
        _ = try habitRecord(habitID)
        let record = try firstStepRecord(habitID)
        guard title != record?.title else { return }
        let step = title.map { HabitFirstStep(habitID: habitID, title: $0) }
        guard step?.isValid ?? true else { throw HabitRepositoryError.invalidFirstStep }
        try commit(.habitUpdated(habitID: habitID)) {
            if let step {
                if let record { record.write(step) } else { context.insert(FirstStepRecord(step)) }
                try outbox.add(step)
            } else if let record {
                context.delete(record)
                try outbox.addDeletion(.firstSteps, HabitFirstStep.id(habitID: habitID), of: habitID)
            }
        }
    }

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
            try outbox.add(start)
        }
        return start
    }

    func finishStart(id: UUID, durationSeconds: Int?, completedStartAction: Bool) throws {
        guard let record = try context.fetch(
            FetchDescriptor<StartRecord>(predicate: #Predicate { $0.id == id })).first
        else { throw HabitRepositoryError.startNotFound }
        try commit(.habitStartFinished(habitID: record.habitID, completedStartAction: completedStartAction)) {
            record.durationSeconds = durationSeconds
            record.completedStartAction = completedStartAction
            let start = try record.read()
            try outbox.add(start)
            if let reward = RewardRules.starting(start, starts: try starts(habitID: start.habitID), known: try rewards()) {
                context.insert(RewardRecord(reward))
            }
        }
    }

    // MARK: Check-ins

    func checkIns() throws -> [CheckIn] {
        try context.fetch(FetchDescriptor<CheckInRecord>(sortBy: [SortDescriptor(\.day)])).map { try $0.read() }
    }

    func checkIn(on day: LocalDay) throws -> CheckIn? { try checkInRecord(day)?.read() }

    func save(_ checkIn: CheckIn) throws {
        let record = try checkInRecord(checkIn.day)
        guard try record?.read() != checkIn else { return }
        try commit(.checkedIn(day: checkIn.day, energy: checkIn.energy)) {
            if let record { record.write(checkIn) } else { context.insert(CheckInRecord(checkIn)) }
            try outbox.add(checkIn)
        }
    }

    // MARK: Profile

    func profile() throws -> Profile { try context.fetch(FetchDescriptor<ProfileRecord>()).first?.read() ?? Profile() }

    func save(_ profile: Profile) throws {
        guard profile.isValid else { throw HabitRepositoryError.invalidProfile }
        guard try self.profile() != profile else { return }
        try commit(.profileChanged) {
            if let record = try context.fetch(FetchDescriptor<ProfileRecord>()).first {
                record.write(profile)
            } else {
                context.insert(ProfileRecord(profile))
            }
            try outbox.add(profile)
        }
    }

    // MARK: Rewards

    func rewards() throws -> [Reward] { try context.fetch(FetchDescriptor<RewardRecord>()).map { try $0.read() } }

    /// - Returns: the badges that finishing the habit brought.
    private func reward(_ entry: HabitEntry, of habit: Habit) throws -> [Badge] {
        var known = try rewards()
        guard let reward = RewardRules.finishing(entry, known: known) else { return [] }
        known.append(reward)
        let monday = entry.day.startOfWeek
        let week = try entries(from: monday, through: monday.adding(days: 6))
            .count { $0.habitID == habit.id && $0.value >= habit.goal.target }
        let badges = RewardRules.badges(known: known, habit: habit, doneThisWeek: week, on: entry.day)
        for earned in [reward] + badges { context.insert(RewardRecord(earned)) }
        return badges.compactMap(\.kind.badge)
    }

    private func rewardRecords(_ id: UUID) throws -> [RewardRecord] {
        try context.fetch(FetchDescriptor<RewardRecord>(predicate: #Predicate { $0.id == id }))
    }

    // MARK: Helpers

    /// Saves everything `changes` did, or none of it.
    private func commit(_ event: AppEvent, _ changes: () throws -> Void) throws {
        do {
            try changes()
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        events.publish(event)
    }

    private func habitRecord(_ id: UUID) throws -> HabitRecord {
        guard let record = try context.fetch(
            FetchDescriptor<HabitRecord>(predicate: #Predicate { $0.id == id })).first
        else { throw HabitRepositoryError.habitNotFound }
        return record
    }

    private func firstStepRecord(_ habitID: UUID) throws -> FirstStepRecord? {
        try context.fetch(
            FetchDescriptor<FirstStepRecord>(predicate: #Predicate { $0.habitID == habitID })).first
    }

    private func checkInRecord(_ day: LocalDay) throws -> CheckInRecord? {
        let id = CheckIn.id(day)
        return try context.fetch(FetchDescriptor<CheckInRecord>(predicate: #Predicate { $0.id == id })).first
    }

    private func entryRecord(_ habitID: UUID, _ day: LocalDay) throws -> EntryRecord? {
        let id = HabitEntry.id(habitID: habitID, day: day)
        return try context.fetch(FetchDescriptor<EntryRecord>(predicate: #Predicate { $0.id == id })).first
    }
}

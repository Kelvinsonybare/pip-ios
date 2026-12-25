import Foundation

/// One notification: Pip mentioning everything that is due at that moment, or
/// something nice about what was done.
struct ReminderPlan: Equatable, Sendable, Identifiable {
    enum Kind: String, Sendable { case habits, summary, week, invitation }

    let kind: Kind
    let day: LocalDay
    let time: TimeOfDay
    /// The habits to do; empty for everything but a reminder.
    let habitIDs: [UUID]
    let title: String
    let body: String

    var id: String { "\(day) \(time) \(kind.rawValue)" }

    /// iOS keeps at most 64 for an app. Leaves room for one of each other kind.
    static let limit = 60

    /// The next reminders, soonest first. They run out by themselves when the app
    /// stays closed for long, rather than pestering somebody who has left.
    /// - Parameters:
    ///   - done: habits that are finished for today.
    ///   - doneForWeek: habits that were done as often as planned this week.
    static func upcoming(
        for habits: [Habit], done: Set<UUID>, doneForWeek: Set<UUID> = [], today: LocalDay, now: TimeOfDay
    ) -> [ReminderPlan] {
        let timed = habits.compactMap { habit in
            habit.reminderTime.flatMap(TimeOfDay.init).map { (habit: habit, time: $0) }
        }
        let nextWeek = today.startOfWeek.adding(days: 7)
        var plans: [ReminderPlan] = []
        for offset in 0..<limit {
            let day = today.adding(days: offset)
            let due = timed.filter { item in
                item.habit.isScheduled(on: day)
                    && (offset > 0 || (item.time > now && !done.contains(item.habit.id)))
                    && (day >= nextWeek || !doneForWeek.contains(item.habit.id))
            }
            for (time, items) in Dictionary(grouping: due, by: { $0.time }).sorted(by: { $0.key < $1.key }) {
                plans.append(ReminderPlan(day: day, time: time, habits: items.map { $0.habit }))
                if plans.count == limit { return plans }
            }
        }
        return plans
    }

    private init(day: LocalDay, time: TimeOfDay, habits: [Habit]) {
        self.init(
            kind: .habits, day: day, time: time, habitIDs: habits.map(\.id),
            title: habits.count == 1
                ? "\(habits[0].icon) \(habits[0].name)" : habits.map(\.name).formatted(.list(type: .and)),
            body: habits.count == 1 ? PipDialogue.invitation(habits[0]) : PipDialogue.motto)
    }

    private init(kind: Kind, day: LocalDay, time: TimeOfDay, habitIDs: [UUID] = [], title: String, body: String) {
        self.kind = kind
        self.day = day
        self.time = time
        self.habitIDs = habitIDs
        self.title = title
        self.body = body
    }

    // MARK: Other things Pip may say

    /// What today came to so far. `nil` if there is nothing nice to say, or it is
    /// past the time.
    static func summary(doneToday: Int, today: LocalDay, now: TimeOfDay) -> ReminderPlan? {
        let time = TimeOfDay(hour: 21, minute: 0)
        guard doneToday > 0, now < time else { return nil }
        return ReminderPlan(
            kind: .summary, day: today, time: time, title: String(localized: "Today with Pip"),
            body: doneToday == 1
                ? String(localized: "We did one little thing today. That counts!")
                : String(localized: "We did \(doneToday) little things today. Sleep well!"))
    }

    /// What the week came to so far, on its last evening.
    static func week(doneThisWeek: Int, today: LocalDay, now: TimeOfDay) -> ReminderPlan? {
        let time = TimeOfDay(hour: 18, minute: 0)
        let sunday = today.startOfWeek.adding(days: 6)
        guard doneThisWeek >= 3, sunday > today || now < time else { return nil }
        return ReminderPlan(
            kind: .week, day: sunday, time: time, title: String(localized: "Look at our week"),
            body: String(localized: "\(doneThisWeek) little things, and counting. They really add up."))
    }

    /// Once, if nobody opens the app for a few days.
    static func invitation(today: LocalDay) -> ReminderPlan {
        ReminderPlan(
            kind: .invitation, day: today.adding(days: 4), time: TimeOfDay(hour: 17, minute: 0),
            title: String(localized: "Pip kept your spot"),
            body: String(localized: "No catching up. Shall we do one little thing?"))
    }
}

import Foundation

/// One notification: Pip mentioning everything that is due at that moment.
struct ReminderPlan: Equatable, Sendable, Identifiable {
    let day: LocalDay
    let time: TimeOfDay
    let habitIDs: [UUID]
    let title: String
    let body: String

    var id: String { "\(day) \(time)" }

    /// iOS keeps at most 64 for an app.
    static let limit = 60

    /// The next reminders, soonest first. They run out by themselves when the app
    /// stays closed for long, rather than pestering somebody who has left.
    /// - Parameter done: habits that are finished for today.
    static func upcoming(
        for habits: [Habit], done: Set<UUID>, today: LocalDay, now: TimeOfDay
    ) -> [ReminderPlan] {
        let timed = habits.compactMap { habit in
            habit.reminderTime.flatMap(TimeOfDay.init).map { (habit: habit, time: $0) }
        }
        var plans: [ReminderPlan] = []
        for offset in 0..<limit {
            let day = today.adding(days: offset)
            let due = timed.filter { item in
                item.habit.isScheduled(on: day)
                    && (offset > 0 || (item.time > now && !done.contains(item.habit.id)))
            }
            for (time, items) in Dictionary(grouping: due, by: { $0.time }).sorted(by: { $0.key < $1.key }) {
                plans.append(ReminderPlan(day: day, time: time, habits: items.map { $0.habit }))
                if plans.count == limit { return plans }
            }
        }
        return plans
    }

    private init(day: LocalDay, time: TimeOfDay, habits: [Habit]) {
        self.day = day
        self.time = time
        habitIDs = habits.map(\.id)
        title = habits.map(\.name).formatted(.list(type: .and))
        body = habits.count == 1 ? PipDialogue.invitation(habits[0]) : PipDialogue.motto
    }
}

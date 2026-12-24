import Foundation

// Rows as Supabase expects them. `user_id` is left out on purpose: habits can be
// created before signing in, and the database fills in the signed-in user.
//
// Optional values are written as explicit nulls, because leaving one out of an
// update would keep the old value.

struct HabitRow: Encodable {
    let habit: Habit

    enum CodingKeys: String, CodingKey {
        case id, name, description, category, icon
        case frequencyType = "frequency_type"
        case frequencyConfig = "frequency_config"
        case reminderTime = "reminder_time"
        case startDate = "start_date"
        case trackingType = "tracking_type"
        case targetValue = "target_value"
        case unit
        case isActive = "is_active"
        case createdAt = "created_at"
    }

    func encode(to encoder: any Encoder) throws {
        var row = encoder.container(keyedBy: CodingKeys.self)
        try row.encode(habit.id, forKey: .id)
        try row.encode(habit.name, forKey: .name)
        try row.encode(habit.details, forKey: .description)
        try row.encode(habit.category, forKey: .category)
        try row.encode(habit.icon, forKey: .icon)
        try row.encode(habit.frequency.type, forKey: .frequencyType)
        try row.encode(habit.frequency.config, forKey: .frequencyConfig)
        switch habit.goal {
        case .once:
            try row.encode("simple", forKey: .trackingType)
            try row.encodeNil(forKey: .targetValue)
            try row.encodeNil(forKey: .unit)
        case .amount(let target, let unit):
            try row.encode("quantity", forKey: .trackingType)
            try row.encode(target, forKey: .targetValue)
            try row.encode(unit, forKey: .unit)
        }
        try row.encode(habit.reminderTime, forKey: .reminderTime)
        try row.encode(habit.startDate, forKey: .startDate)
        try row.encode(habit.isActive, forKey: .isActive)
        try row.encode(habit.createdAt, forKey: .createdAt)
    }
}

struct EntryRow: Encodable {
    let entry: HabitEntry

    enum CodingKeys: String, CodingKey {
        case id
        case habitID = "habit_id"
        case day = "scheduled_date"
        case value
        case loggedAt = "completed_at"
    }

    func encode(to encoder: any Encoder) throws {
        var row = encoder.container(keyedBy: CodingKeys.self)
        try row.encode(entry.id, forKey: .id)
        try row.encode(entry.habitID, forKey: .habitID)
        try row.encode(entry.day, forKey: .day)
        try row.encode(entry.value, forKey: .value)
        try row.encode(entry.loggedAt, forKey: .loggedAt)
    }
}

struct StartRow: Encodable {
    let start: HabitStart

    enum CodingKeys: String, CodingKey {
        case id
        case habitID = "habit_id"
        case kind = "start_type"
        case startedAt = "started_at"
        case durationSeconds = "duration_seconds"
        case completedStartAction = "completed_start_action"
    }

    func encode(to encoder: any Encoder) throws {
        var row = encoder.container(keyedBy: CodingKeys.self)
        try row.encode(start.id, forKey: .id)
        try row.encode(start.habitID, forKey: .habitID)
        try row.encode(start.kind, forKey: .kind)
        try row.encode(start.startedAt, forKey: .startedAt)
        try row.encode(start.durationSeconds, forKey: .durationSeconds)
        try row.encode(start.completedStartAction, forKey: .completedStartAction)
    }
}

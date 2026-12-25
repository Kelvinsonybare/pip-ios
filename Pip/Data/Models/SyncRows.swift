import Foundation
import Supabase

// Rows as Supabase sends and expects them. `user_id` is left out on purpose:
// habits can be created before signing in, and the database fills in the
// signed-in user.
//
// Optional values are written as explicit nulls, because leaving one out of an
// update would keep the old value.

/// JSON the way Supabase reads and writes it, down to the milliseconds.
enum SyncJSON {
    static let encoder = PostgrestClient.Configuration.jsonEncoder
    static let decoder = PostgrestClient.Configuration.jsonDecoder
}

/// Everything in an account, as of one moment. The result of `my_habit_data()`.
struct AccountData: Decodable, Sendable {
    var habits: [HabitRow]
    var completions: [EntryRow]
    var starts: [StartRow]
    var firstSteps: [FirstStepRow]
    var checkIns: [CheckInRow]
    /// One, unless the account was just deleted.
    var profiles: [ProfileRow]
    var rewards: [RewardRow]

    enum CodingKeys: String, CodingKey {
        case habits, completions, starts, profiles, rewards
        case firstSteps = "start_actions"
        case checkIns = "checkins"
    }
}

struct HabitRow: Codable, Sendable {
    let habit: Habit

    enum CodingKeys: String, CodingKey {
        case id, name, description, category, icon, color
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

    init(habit: Habit) { self.habit = habit }

    init(from decoder: any Decoder) throws {
        let row = try decoder.container(keyedBy: CodingKeys.self)
        let type = try row.decode(String.self, forKey: .frequencyType)
        let config = try row.decode(HabitFrequency.Config.self, forKey: .frequencyConfig)
        guard let frequency = HabitFrequency(type: type, config: config) else {
            throw DecodingError.dataCorruptedError(
                forKey: .frequencyType, in: row, debugDescription: "Not a frequency: \(type)")
        }
        let goal: HabitGoal = if let target = try row.decodeIfPresent(Int.self, forKey: .targetValue),
                                 let unit = try row.decodeIfPresent(String.self, forKey: .unit) {
            .amount(target, unit: unit)
        } else {
            .once
        }
        habit = Habit(
            id: try row.decode(UUID.self, forKey: .id),
            name: try row.decode(String.self, forKey: .name),
            details: try row.decodeIfPresent(String.self, forKey: .description),
            category: try row.decode(String.self, forKey: .category),
            icon: try row.decode(String.self, forKey: .icon),
            color: try row.decodeIfPresent(String.self, forKey: .color).flatMap(HabitTheme.init),
            goal: goal, frequency: frequency,
            // Postgres adds the seconds.
            reminderTime: try row.decodeIfPresent(String.self, forKey: .reminderTime).map { String($0.prefix(5)) },
            startDate: try row.decode(LocalDay.self, forKey: .startDate),
            isActive: try row.decode(Bool.self, forKey: .isActive),
            createdAt: try row.decode(Date.self, forKey: .createdAt))
    }

    func encode(to encoder: any Encoder) throws {
        var row = encoder.container(keyedBy: CodingKeys.self)
        try row.encode(habit.id, forKey: .id)
        try row.encode(habit.name, forKey: .name)
        try row.encode(habit.details, forKey: .description)
        try row.encode(habit.category, forKey: .category)
        try row.encode(habit.icon, forKey: .icon)
        try row.encode(habit.color?.rawValue, forKey: .color)
        try row.encode(habit.frequency.type, forKey: .frequencyType)
        try row.encode(habit.frequency.config, forKey: .frequencyConfig)
        switch habit.goal {
        case .once:
            try row.encode("simple", forKey: .trackingType)
            try row.encodeNil(forKey: .targetValue)
            try row.encodeNil(forKey: .unit)
        case .amount(let target, let unit):
            try row.encode(habit.goal.isTime ? "duration" : "quantity", forKey: .trackingType)
            try row.encode(target, forKey: .targetValue)
            try row.encode(unit, forKey: .unit)
        }
        try row.encode(habit.reminderTime, forKey: .reminderTime)
        try row.encode(habit.startDate, forKey: .startDate)
        try row.encode(habit.isActive, forKey: .isActive)
        try row.encode(habit.createdAt, forKey: .createdAt)
    }
}

struct EntryRow: Codable, Sendable {
    let entry: HabitEntry

    enum CodingKeys: String, CodingKey {
        case id
        case habitID = "habit_id"
        case day = "scheduled_date"
        case value
        case loggedAt = "completed_at"
    }

    init(entry: HabitEntry) { self.entry = entry }

    init(from decoder: any Decoder) throws {
        let row = try decoder.container(keyedBy: CodingKeys.self)
        entry = HabitEntry(
            habitID: try row.decode(UUID.self, forKey: .habitID),
            day: try row.decode(LocalDay.self, forKey: .day),
            value: try row.decode(Int.self, forKey: .value),
            loggedAt: try row.decode(Date.self, forKey: .loggedAt))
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

struct StartRow: Codable, Sendable {
    let start: HabitStart

    enum CodingKeys: String, CodingKey {
        case id
        case habitID = "habit_id"
        case kind = "start_type"
        case startedAt = "started_at"
        case durationSeconds = "duration_seconds"
        case completedStartAction = "completed_start_action"
    }

    init(start: HabitStart) { self.start = start }

    init(from decoder: any Decoder) throws {
        let row = try decoder.container(keyedBy: CodingKeys.self)
        start = HabitStart(
            id: try row.decode(UUID.self, forKey: .id),
            habitID: try row.decode(UUID.self, forKey: .habitID),
            kind: try row.decode(HabitStart.Kind.self, forKey: .kind),
            startedAt: try row.decode(Date.self, forKey: .startedAt),
            durationSeconds: try row.decodeIfPresent(Int.self, forKey: .durationSeconds),
            completedStartAction: try row.decode(Bool.self, forKey: .completedStartAction))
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

struct FirstStepRow: Codable, Sendable {
    let step: HabitFirstStep

    enum CodingKeys: String, CodingKey {
        case id, title
        case habitID = "habit_id"
        case isDefault = "is_default"
    }

    init(step: HabitFirstStep) { self.step = step }

    init(from decoder: any Decoder) throws {
        let row = try decoder.container(keyedBy: CodingKeys.self)
        step = HabitFirstStep(
            habitID: try row.decode(UUID.self, forKey: .habitID),
            title: try row.decode(String.self, forKey: .title))
    }

    func encode(to encoder: any Encoder) throws {
        var row = encoder.container(keyedBy: CodingKeys.self)
        try row.encode(step.id, forKey: .id)
        try row.encode(step.habitID, forKey: .habitID)
        try row.encode(step.title, forKey: .title)
        // The one that a habit starts with. The database allows others as well.
        try row.encode(true, forKey: .isDefault)
    }
}

struct CheckInRow: Codable, Sendable {
    let checkIn: CheckIn

    /// Leaves out the id, because the server's belongs to one user's day and the
    /// app only knows the day.
    enum CodingKeys: String, CodingKey {
        case day = "checkin_date"
        case energy = "energy_selection"
    }

    init(checkIn: CheckIn) { self.checkIn = checkIn }

    init(from decoder: any Decoder) throws {
        let row = try decoder.container(keyedBy: CodingKeys.self)
        checkIn = CheckIn(
            day: try row.decode(LocalDay.self, forKey: .day),
            energy: try row.decode(Energy.self, forKey: .energy))
    }

    func encode(to encoder: any Encoder) throws {
        var row = encoder.container(keyedBy: CodingKeys.self)
        try row.encode(checkIn.day, forKey: .day)
        try row.encode(checkIn.energy, forKey: .energy)
    }
}

struct ProfileRow: Codable, Sendable {
    let profile: Profile

    enum CodingKeys: String, CodingKey {
        case name = "display_name"
        case coat
    }

    init(profile: Profile) { self.profile = profile }

    init(from decoder: any Decoder) throws {
        let row = try decoder.container(keyedBy: CodingKeys.self)
        profile = Profile(
            name: try row.decode(String.self, forKey: .name),
            coat: Coat(rawValue: try row.decode(String.self, forKey: .coat)) ?? .blue)
    }

    func encode(to encoder: any Encoder) throws {
        var row = encoder.container(keyedBy: CodingKeys.self)
        try row.encode(profile.name, forKey: .name)
        try row.encode(profile.coat.rawValue, forKey: .coat)
    }
}

/// Only ever read.
struct RewardRow: Decodable, Sendable {
    /// `nil` for something that a later version of Pip gives.
    let reward: Reward?

    enum CodingKeys: String, CodingKey {
        case kind = "event_type"
        case id = "reference_id"
        case points, day, badge
    }

    init(reward: Reward) { self.reward = reward }

    init(from decoder: any Decoder) throws {
        let row = try decoder.container(keyedBy: CodingKeys.self)
        let badge = try row.decodeIfPresent(String.self, forKey: .badge)
        guard let kind = Reward.Kind(name: try row.decode(String.self, forKey: .kind), badge: badge) else {
            reward = nil
            return
        }
        reward = Reward(
            // The database has its own ids for badges.
            id: try kind.badge.map(Reward.id) ?? row.decode(UUID.self, forKey: .id), kind: kind,
            points: try row.decode(Int.self, forKey: .points),
            day: try row.decodeIfPresent(LocalDay.self, forKey: .day))
    }
}

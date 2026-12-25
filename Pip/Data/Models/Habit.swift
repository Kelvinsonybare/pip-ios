import CryptoKit
import Foundation

struct Habit: Identifiable, Equatable, Sendable {
    let id: UUID
    var name: String
    var details: String?
    var category: String
    var icon: String
    /// `nil` for the colour of its category.
    var color: HabitTheme?
    var goal: HabitGoal
    var frequency: HabitFrequency
    /// `HH:mm`, in whatever time zone the user is in.
    var reminderTime: String?
    var startDate: LocalDay
    /// `false` while the habit is paused.
    var isActive: Bool
    let createdAt: Date

    init(
        id: UUID = UUID(), name: String, details: String? = nil, category: String, icon: String,
        color: HabitTheme? = nil, goal: HabitGoal = .once, frequency: HabitFrequency = .daily, reminderTime: String? = nil, startDate: LocalDay,
        isActive: Bool = true, createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.details = details
        self.category = category
        self.icon = icon
        self.color = color
        self.goal = goal
        self.frequency = frequency
        self.reminderTime = reminderTime
        self.startDate = startDate
        self.isActive = isActive
        self.createdAt = createdAt
    }

    var theme: HabitTheme { color ?? HabitTheme(category: category) }

    func isScheduled(on day: LocalDay) -> Bool {
        isActive && day >= startDate && frequency.includes(day)
    }

    /// Whether a number of times a week was reached. Other habits have their days.
    /// - Parameter count: on how many days of the week it was finished.
    func isDoneForWeek(_ count: Int) -> Bool {
        if case .weeklyTarget(let times) = frequency { count >= times } else { false }
    }

    /// Mirrors the database's checks, so that a habit accepted offline is not
    /// rejected later when it syncs.
    var isValid: Bool {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let category = category.trimmingCharacters(in: .whitespacesAndNewlines)
        // Postgres counts code points; Swift's `count` would count a whole emoji as one.
        return !name.isEmpty && self.name.unicodeScalars.count <= 80
            && !category.isEmpty && self.category.unicodeScalars.count <= 40
            && (1...64).contains(icon.unicodeScalars.count)
            && (details?.unicodeScalars.count ?? 0) <= 500
            && (reminderTime.map { TimeOfDay($0) != nil } ?? true)
            && goal.isValid && frequency.isValid
    }
}

/// What it takes to finish a habit for the day.
enum HabitGoal: Hashable, Sendable {
    case once
    case amount(Int, unit: String)

    var target: Int {
        switch self {
        case .once: 1
        case .amount(let target, _): target
        }
    }

    /// How much one tap adds: 1 glass, but 500 steps.
    var step: Int {
        guard target > 12 else { return 1 }
        let steps = [1, 5, 10, 25, 50, 100, 250, 500, 1_000, 2_500, 5_000]
        return steps.first { $0 * 8 >= target } ?? 10_000
    }

    /// Whether a clock can count it.
    var isTime: Bool { if case .amount(_, unit: "Minutes") = self { true } else { false } }

    /// Mirrors the database's checks.
    var isValid: Bool {
        switch self {
        case .once: true
        case .amount(let target, let unit):
            target > 0 && (1...24).contains(unit.unicodeScalars.count)
                && !unit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
}

/// How much of a habit was done on one day. Stored in `habit_completions`.
struct HabitEntry: Identifiable, Equatable, Sendable {
    let habitID: UUID
    let day: LocalDay
    var value: Int
    /// When the value last changed.
    var loggedAt: Date

    var id: UUID { Self.id(habitID: habitID, day: day) }

    static func id(habitID: UUID, day: LocalDay) -> UUID { habitID.id(for: day.description) }
}

/// The small first action that somebody chose for a habit themselves. Without one,
/// Pip suggests something. Stored in `habit_start_actions`.
struct HabitFirstStep: Identifiable, Equatable, Sendable {
    let habitID: UUID
    var title: String

    /// A habit has at most one.
    var id: UUID { Self.id(habitID: habitID) }

    static func id(habitID: UUID) -> UUID { habitID.id(for: "first step") }

    /// Mirrors the database's checks.
    var isValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title.unicodeScalars.count <= 120
    }
}

extension UUID {
    /// The id of something that there is only one of, within what has this id. It is
    /// the same on every device (a version 5 UUID), so two phones that add it offline
    /// still mean the same row.
    func id(for name: String) -> UUID {
        var hash = Insecure.SHA1()
        withUnsafeBytes(of: uuid) { hash.update(bufferPointer: $0) }
        hash.update(data: Data(name.utf8))
        var bytes = Array(hash.finalize().prefix(16))
        bytes[6] = bytes[6] & 0x0F | 0x50
        bytes[8] = bytes[8] & 0x3F | 0x80
        return bytes.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
    }
}

/// Beginning a habit. Never counts as completing it.
struct HabitStart: Identifiable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case twoMinute = "two_minute"
        case full
    }

    let id: UUID
    let habitID: UUID
    let kind: Kind
    let startedAt: Date
    /// How long the timer ran; `nil` without one.
    var durationSeconds: Int?
    var completedStartAction: Bool
}

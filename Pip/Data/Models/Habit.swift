import Foundation

/// Quantity and duration tracking arrive in Phase 2; the database already
/// allows for them.
struct Habit: Identifiable, Equatable, Sendable {
    let id: UUID
    var name: String
    var details: String?
    var category: String
    var icon: String
    var frequency: HabitFrequency
    /// `HH:mm`, in whatever time zone the user is in.
    var reminderTime: String?
    var startDate: LocalDay
    /// `false` while the habit is paused.
    var isActive: Bool
    let createdAt: Date

    init(
        id: UUID = UUID(), name: String, details: String? = nil, category: String, icon: String,
        frequency: HabitFrequency = .daily, reminderTime: String? = nil, startDate: LocalDay,
        isActive: Bool = true, createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.details = details
        self.category = category
        self.icon = icon
        self.frequency = frequency
        self.reminderTime = reminderTime
        self.startDate = startDate
        self.isActive = isActive
        self.createdAt = createdAt
    }

    func isScheduled(on day: LocalDay) -> Bool {
        isActive && day >= startDate && frequency.includes(day)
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
            && (reminderTime.map(Self.isTime) ?? true)
            && frequency.isValid
    }

    private static func isTime(_ string: String) -> Bool {
        string.wholeMatch(of: /([01][0-9]|2[0-3]):[0-5][0-9]/) != nil
    }
}

struct HabitCompletion: Identifiable, Equatable, Sendable {
    let id: UUID
    let habitID: UUID
    let day: LocalDay
    let completedAt: Date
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
    var durationSeconds: Int?
    var completedStartAction: Bool
}

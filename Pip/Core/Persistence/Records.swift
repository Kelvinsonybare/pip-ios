import Foundation
import SwiftData

// How data is stored on the device. Features use the types in Data/Models.
//
// Once the app has shipped, never edit these in place: add a PipSchemaV2 and a
// migration plan, or existing users' databases will not open.

enum PipSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [
            HabitRecord.self, EntryRecord.self, StartRecord.self, PendingOperation.self,
            AccountRecord.self, FirstStepRecord.self, CheckInRecord.self,
            ProfileRecord.self, RewardRecord.self,
        ]
    }

    @Model
    final class HabitRecord {
        @Attribute(.unique) var id: UUID
        var name: String
        var details: String?
        var category: String
        var icon: String
        var color: String?
        /// `nil` for habits that are simply done or not.
        var target: Int?
        var unit: String?
        var frequencyType: String
        var weekdays: [Int]?
        var timesPerWeek: Int?
        var reminderTime: String?
        var startDate: String
        var isActive: Bool
        var createdAt: Date

        init(_ habit: Habit) {
            id = habit.id
            name = habit.name
            details = habit.details
            category = habit.category
            icon = habit.icon
            color = habit.color?.rawValue
            if case .amount(let target, let unit) = habit.goal {
                self.target = target
                self.unit = unit
            }
            frequencyType = habit.frequency.type
            weekdays = habit.frequency.config.weekdays
            timesPerWeek = habit.frequency.config.timesPerWeek
            reminderTime = habit.reminderTime
            startDate = habit.startDate.description
            isActive = habit.isActive
            createdAt = habit.createdAt
        }
    }

    @Model
    final class EntryRecord {
        @Attribute(.unique) var id: UUID
        var habitID: UUID
        var day: String
        var value: Int
        var loggedAt: Date

        init(_ entry: HabitEntry) {
            id = entry.id
            habitID = entry.habitID
            day = entry.day.description
            value = entry.value
            loggedAt = entry.loggedAt
        }
    }

    @Model
    final class StartRecord {
        @Attribute(.unique) var id: UUID
        var habitID: UUID
        var kind: String
        var startedAt: Date
        var durationSeconds: Int?
        var completedStartAction: Bool

        init(_ start: HabitStart) {
            id = start.id
            habitID = start.habitID
            kind = start.kind.rawValue
            startedAt = start.startedAt
            durationSeconds = start.durationSeconds
            completedStartAction = start.completedStartAction
        }
    }

    @Model
    final class FirstStepRecord {
        @Attribute(.unique) var id: UUID
        var habitID: UUID
        var title: String

        init(_ step: HabitFirstStep) {
            id = step.id
            habitID = step.habitID
            title = step.title
        }
    }

    @Model
    final class CheckInRecord {
        @Attribute(.unique) var id: UUID
        var day: String
        var energy: String

        init(_ checkIn: CheckIn) {
            id = checkIn.id
            day = checkIn.day.description
            energy = checkIn.energy.rawValue
        }
    }

    /// At most one.
    @Model
    final class ProfileRecord {
        @Attribute(.unique) var id: UUID
        var name: String
        var coat: String

        init(_ profile: Profile) {
            id = profile.id
            name = profile.name
            coat = profile.coat.rawValue
        }
    }

    /// Never sent anywhere: the database works out its own, and those replace these.
    @Model
    final class RewardRecord {
        @Attribute(.unique) var id: UUID
        var kind: String
        var badge: String?
        var points: Int
        var day: String?

        init(_ reward: Reward) {
            id = reward.id
            kind = reward.kind.name
            badge = reward.kind.badge?.rawValue
            points = reward.points
            day = reward.day?.description
        }
    }

    /// A change waiting to be sent to Supabase, stored in the same save as the
    /// change itself so that neither can exist without the other.
    @Model
    final class PendingOperation {
        /// Stays the same across retries.
        @Attribute(.unique) var id: UUID
        /// Operations are sent in this order: a habit before its completions.
        @Attribute(.unique) var sequence: Int
        var table: String
        var kind: String
        var rowID: UUID
        /// The habit the row belongs to; the row itself if there is none.
        var habitID: UUID?
        /// The row as JSON, ready to send. `nil` for deletions.
        var payload: Data?
        var attempts: Int
        var lastError: String?

        init(sequence: Int, table: SyncTable, kind: SyncKind, rowID: UUID, habitID: UUID, payload: Data?) {
            id = UUID()
            self.sequence = sequence
            self.table = table.rawValue
            self.kind = kind.rawValue
            self.rowID = rowID
            self.habitID = habitID
            self.payload = payload
            attempts = 0
        }
    }

    /// Whose habits these are, once somebody has signed in. At most one row. It is
    /// erased together with the habits, so one person's can never be sent to
    /// another person's account.
    @Model
    final class AccountRecord {
        @Attribute(.unique) var userID: UUID

        init(userID: UUID) { self.userID = userID }
    }
}

typealias HabitRecord = PipSchemaV1.HabitRecord
typealias EntryRecord = PipSchemaV1.EntryRecord
typealias StartRecord = PipSchemaV1.StartRecord
typealias FirstStepRecord = PipSchemaV1.FirstStepRecord
typealias CheckInRecord = PipSchemaV1.CheckInRecord
typealias ProfileRecord = PipSchemaV1.ProfileRecord
typealias RewardRecord = PipSchemaV1.RewardRecord
typealias PendingOperation = PipSchemaV1.PendingOperation
typealias AccountRecord = PipSchemaV1.AccountRecord

enum SyncTable: String, CaseIterable, Sendable {
    case habits
    case entries = "habit_completions"
    case starts = "habit_starts"
    case firstSteps = "habit_start_actions"
    case checkIns = "daily_checkins"
    case profiles

    /// Whether its rows only exist along with a habit.
    var belongsToHabit: Bool { self != .habits && self != .checkIns && self != .profiles }

    /// The columns that tell whether a row is already there.
    var identity: String { self == .checkIns ? "user_id,checkin_date" : "id" }
}

enum SyncKind: String, Sendable {
    /// Creates the row, or replaces it if it is already there.
    case insert
    /// Changes the row only if it still exists, so that editing a habit does not
    /// bring it back after another device deleted it.
    case update
    case delete
}

enum PipModelContainer {
    enum Location {
        case standard
        case file(URL)
        case memory
    }

    static func make(_ location: Location = .standard) throws -> ModelContainer {
        if case .standard = location {
            // Missing on first launch; Core Data copes, but logs a page of errors.
            try FileManager.default.createDirectory(
                at: .applicationSupportDirectory, withIntermediateDirectories: true)
        }
        let schema = Schema(versionedSchema: PipSchemaV1.self)
        // Supabase does the syncing, so SwiftData's own CloudKit sync stays off.
        let configuration = switch location {
        case .standard: ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        case .file(let url): ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        case .memory:
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, configurations: configuration)
    }
}

import Foundation
import SwiftData

// How data is stored on the device. Features use the types in Data/Models.
//
// Once the app has shipped, never edit these in place: add a PipSchemaV2 and a
// migration plan, or existing users' databases will not open.

enum PipSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [HabitRecord.self, CompletionRecord.self, StartRecord.self, PendingOperation.self]
    }

    @Model
    final class HabitRecord {
        @Attribute(.unique) var id: UUID
        var name: String
        var details: String?
        var category: String
        var icon: String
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
    final class CompletionRecord {
        @Attribute(.unique) var id: UUID
        var habitID: UUID
        var day: String
        var completedAt: Date

        init(_ completion: HabitCompletion) {
            id = completion.id
            habitID = completion.habitID
            day = completion.day.description
            completedAt = completion.completedAt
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
        /// The row as JSON, ready to send. `nil` for deletions.
        var payload: Data?
        var attempts: Int
        var lastError: String?

        init(sequence: Int, table: SyncTable, kind: SyncKind, rowID: UUID, payload: Data?) {
            id = UUID()
            self.sequence = sequence
            self.table = table.rawValue
            self.kind = kind.rawValue
            self.rowID = rowID
            self.payload = payload
            attempts = 0
        }
    }
}

typealias HabitRecord = PipSchemaV1.HabitRecord
typealias CompletionRecord = PipSchemaV1.CompletionRecord
typealias StartRecord = PipSchemaV1.StartRecord
typealias PendingOperation = PipSchemaV1.PendingOperation

enum SyncTable: String, Sendable {
    case habits
    case completions = "habit_completions"
    case starts = "habit_starts"
}

enum SyncKind: String, Sendable {
    case insert, update, delete
}

enum PipModelContainer {
    /// - Parameter url: where to store the database; `nil` for the default place.
    static func make(url: URL? = nil) throws -> ModelContainer {
        if url == nil {
            // Missing on first launch; Core Data copes, but logs a page of errors.
            try FileManager.default.createDirectory(
                at: .applicationSupportDirectory, withIntermediateDirectories: true)
        }
        let schema = Schema(versionedSchema: PipSchemaV1.self)
        // Supabase does the syncing, so SwiftData's own CloudKit sync stays off.
        let configuration = url.map { ModelConfiguration(schema: schema, url: $0, cloudKitDatabase: .none) }
            ?? ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: configuration)
    }
}

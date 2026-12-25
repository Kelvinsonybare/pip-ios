#if DEBUG
import Foundation

/// Stands in for Supabase in tests, previews and screenshots. Keeps rows as the
/// JSON it was sent, and enforces the rules of the real tables that matter to
/// syncing.
@MainActor
final class DemoBackend: AccountService, SyncRemote {
    static let code = "123456"

    var current: Account?
    var isOnline = true
    /// Rows to refuse, the way the database refuses invalid ones.
    var refused: Set<UUID> = []
    /// Runs while an answer is on its way.
    var whileFetching: (() -> Void)?
    private(set) var requests = 0
    private(set) var rows: [SyncTable: [UUID: Data]] = [:]
    private var accounts: [String: UUID] = [:]

    func fill(from repository: any HabitRepository) throws {
        for habit in try repository.habits() {
            rows[.habits, default: [:]][habit.id] = try SyncJSON.encoder.encode(HabitRow(habit: habit))
        }
        let today = LocalDay(.now)
        for entry in try repository.entries(from: today.adding(days: -30), through: today) {
            rows[.entries, default: [:]][entry.id] = try SyncJSON.encoder.encode(EntryRow(entry: entry))
        }
    }

    // MARK: Account

    func sendCode(to email: String) async throws {
        guard isOnline else { throw AccountError.offline }
    }

    func signIn(email: String, code: String) async throws -> Account {
        guard isOnline else { throw AccountError.offline }
        guard code == Self.code else { throw AccountError.badCode }
        let account = Account(id: accounts[email] ?? UUID(), email: email)
        accounts[email] = account.id
        current = account
        return account
    }

    func signInWithApple(idToken: String, nonce: String) async throws -> Account {
        throw AccountError.unknown
    }

    func signOut() async { current = nil }

    func deleteAccount() async throws {
        guard isOnline else { throw AccountError.offline }
        rows = [:]
    }

    // MARK: Sync

    func userID() async throws -> UUID {
        guard let current else { throw SyncError.signedOut }
        guard isOnline else { throw URLError(.notConnectedToInternet) }
        return current.id
    }

    func send(_ changes: [PendingChange]) async throws {
        requests += 1
        guard isOnline else { throw URLError(.notConnectedToInternet) }
        // All or nothing, like a single statement.
        for change in changes {
            if refused.contains(change.rowID) { throw SyncError.rejected("refused") }
            if change.kind == .insert, change.table.belongsToHabit, rows[.habits]?[change.habitID] == nil {
                throw SyncError.habitGone
            }
        }
        for change in changes {
            switch change.kind {
            case .insert:
                rows[change.table, default: [:]][change.rowID] = change.payload
            case .update:
                if rows[change.table]?[change.rowID] != nil { rows[change.table]?[change.rowID] = change.payload }
            case .delete:
                delete(change.rowID, from: change.table)
            }
        }
    }

    func delete(_ id: UUID, from table: SyncTable) {
        rows[table]?[id] = nil
        guard table == .habits, let data = try? stored() else { return }
        for entry in data.completions.map(\.entry) where entry.habitID == id { rows[.entries]?[entry.id] = nil }
        for start in data.starts.map(\.start) where start.habitID == id { rows[.starts]?[start.id] = nil }
        for step in data.firstSteps.map(\.step) where step.habitID == id { rows[.firstSteps]?[step.id] = nil }
    }

    func fetchAll() async throws -> AccountData {
        guard isOnline else { throw URLError(.notConnectedToInternet) }
        let data = try stored()
        whileFetching?()
        return data
    }

    func stored() throws -> AccountData {
        func decode<Row: Decodable>(_ table: SyncTable) throws -> [Row] {
            try (rows[table] ?? [:]).values.map { try SyncJSON.decoder.decode(Row.self, from: $0) }
        }
        return AccountData(
            habits: try decode(.habits), completions: try decode(.entries), starts: try decode(.starts),
            firstSteps: try decode(.firstSteps), checkIns: try decode(.checkIns))
    }
}
#endif

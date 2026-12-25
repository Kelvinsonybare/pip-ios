#if DEBUG
import Foundation

/// Stands in for Supabase in tests, previews and screenshots. Keeps rows as the
/// JSON it was sent, and enforces the rules of the real tables that matter to
/// syncing.
@MainActor
final class DemoBackend: AccountService, SyncRemote, UsageRemote {
    static let code = "123456"

    var current: Account?
    var isOnline = true
    /// Rows to refuse, the way the database refuses invalid ones.
    var refused: Set<UUID> = []
    /// Runs while an answer is on its way.
    var whileFetching: (() -> Void)?
    private(set) var requests = 0
    private(set) var rows: [SyncTable: [UUID: Data]] = [:]
    /// What the triggers in the database gave.
    private(set) var rewards: [Reward] = []
    private var accounts: [String: UUID] = [:]

    func fill(from repository: any HabitRepository) throws {
        for habit in try repository.habits() {
            rows[.habits, default: [:]][habit.id] = try SyncJSON.encoder.encode(HabitRow(habit: habit))
        }
        rewards = try repository.rewards()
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
        let account = Account(id: accounts[email] ?? UUID(), email: email, isNew: accounts[email] == nil)
        accounts[email] = account.id
        current = account
        return account
    }

    func signInWithApple(idToken: String, nonce: String) async throws -> Account {
        throw AccountError.unknown
    }

    func signOut() async { current = nil }

    func deleteAccount(appleCode: String?) async throws {
        guard isOnline else { throw AccountError.offline }
        rows = [:]
        rewards = []
    }

    // MARK: Usage

    private(set) var usage: [UUID: [UsageRecord]] = [:]

    func log(_ records: [UsageRecord], install: UUID, version: String) async throws {
        guard isOnline else { throw URLError(.notConnectedToInternet) }
        usage[install, default: []] += records
    }

    func forget(install: UUID) async throws {
        guard isOnline else { throw URLError(.notConnectedToInternet) }
        usage[install] = nil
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
                try reward(change)
            case .update:
                // Everybody has a profile from the start.
                if change.table == .profiles || rows[change.table]?[change.rowID] != nil {
                    rows[change.table, default: [:]][change.rowID] = change.payload
                }
            case .delete:
                delete(change.rowID, from: change.table)
                if change.table == .entries { rewards.removeAll { $0.id == change.rowID } }
            }
        }
    }

    /// The same as `private.reward_completion` and `private.reward_start`.
    private func reward(_ change: PendingChange) throws {
        let data = try stored()
        guard let habit = data.habits.map(\.habit).first(where: { $0.id == change.habitID }) else { return }
        if let start = data.starts.map(\.start).first(where: { $0.id == change.rowID }) {
            let starts = data.starts.map(\.start).filter { $0.habitID == habit.id }
            rewards += [RewardRules.starting(start, starts: starts, known: rewards)].compactMap { $0 }
        }
        let entries = data.completions.map(\.entry).filter { $0.habitID == habit.id }
        guard let entry = entries.first(where: { $0.id == change.rowID }) else { return }
        guard entry.value >= habit.goal.target else { return rewards.removeAll { $0.id == entry.id } }
        guard let reward = RewardRules.finishing(entry, known: rewards) else { return }
        rewards.append(reward)
        let week = entries.count { $0.day.startOfWeek == entry.day.startOfWeek && $0.value >= habit.goal.target }
        rewards += RewardRules.badges(known: rewards, habit: habit, doneThisWeek: week, on: entry.day)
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
            firstSteps: try decode(.firstSteps), checkIns: try decode(.checkIns), profiles: try decode(.profiles),
            rewards: rewards.map(RewardRow.init))
    }
}
#endif

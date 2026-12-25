import Foundation
import Supabase

/// The only place that talks to Supabase.
@MainActor
final class SupabaseBackend {
    private let client: SupabaseClient

    init(client: SupabaseClient) { self.client = client }
}

// MARK: Account

extension SupabaseBackend: AccountService {
    var current: Account? { client.auth.currentUser.map(Account.init) }

    func sendCode(to email: String) async throws {
        try await translatingErrors { try await client.auth.signInWithOTP(email: email) }
    }

    func signIn(email: String, code: String) async throws -> Account {
        try await translatingErrors {
            Account(try await client.auth.verifyOTP(email: email, token: code, type: .email).user)
        }
    }

    func signInWithApple(idToken: String, nonce: String) async throws -> Account {
        try await translatingErrors {
            Account(try await client.auth.signInWithIdToken(
                credentials: .init(provider: .apple, idToken: idToken, nonce: nonce)).user)
        }
    }

    func signOut() async {
        // Forgets the session on this device first, so it works offline too.
        // Other devices stay signed in.
        try? await client.auth.signOut(scope: .local)
    }

    func deleteAccount(appleCode: String?) async throws {
        try await translatingErrors {
            // Fails if the session is no longer good, instead of asking as nobody.
            _ = try await client.auth.session
            if let appleCode {
                // Trouble there must not keep anybody from leaving.
                try? await client.functions.invoke("revoke-apple", options: .init(body: ["code": appleCode]))
            }
            try await client.rpc("delete_account").execute()
        }
    }

    private func translatingErrors<Result>(_ work: @MainActor () async throws -> Result) async throws -> Result {
        do {
            return try await work()
        } catch let error as AuthError {
            throw switch error.errorCode {
            case .otpExpired, .invalidCredentials: AccountError.badCode
            case .overEmailSendRateLimit, .overRequestRateLimit: AccountError.tooMany
            case .validationFailed, .init("email_address_invalid"): AccountError.badEmail
            default: AccountError.unknown
            }
        } catch is URLError {
            throw AccountError.offline
        } catch {
            throw AccountError.unknown
        }
    }
}

private extension Account {
    init(_ user: User) {
        self.init(
            id: user.id, email: user.email, isNew: Date.now.timeIntervalSince(user.createdAt) < 600,
            usesApple: user.appMetadata["provider"]?.stringValue == "apple")
    }
}

// MARK: Usage

extension SupabaseBackend: UsageRemote {
    private struct Batch: Encodable {
        let install: UUID
        let version: String
        let events: [UsageRecord]
    }

    func log(_ records: [UsageRecord], install: UUID, version: String) async throws {
        try await client.rpc("log_usage", params: Batch(install: install, version: version, events: records)).execute()
    }

    func forget(install: UUID) async throws {
        try await client.rpc("forget_usage", params: ["install": install]).execute()
    }
}

// MARK: Sync

extension SupabaseBackend: SyncRemote {
    func userID() async throws -> UUID {
        do {
            // Renews the session if it has run out.
            return try await client.auth.session.user.id
        } catch let error as AuthError {
            // A refused session is removed; a server that is merely down keeps it.
            throw client.auth.currentSession == nil ? SyncError.signedOut : error
        }
    }

    func send(_ changes: [PendingChange]) async throws {
        guard let first = changes.first else { return }
        let table = client.from(first.table.rawValue)
        do {
            switch first.kind {
            case .insert:
                let rows = try changes.map(row)
                try await table.upsert(rows, onConflict: first.table.identity, returning: .minimal).execute()
            case .update:
                let id = try await first.table == .profiles ? userID() : first.rowID
                try await table.update(row(first), returning: .minimal).eq("id", value: id).execute()
            case .delete:
                try await table.delete(returning: .minimal).eq("id", value: first.rowID).execute()
            }
        } catch let error as PostgrestError {
            throw Self.meaning(of: error, in: first.table)
        }
    }

    func fetchAll() async throws -> AccountData {
        try await client.rpc("my_habit_data").execute().value
    }

    private func row(_ change: PendingChange) throws -> AnyJSON {
        try SyncJSON.decoder.decode(AnyJSON.self, from: change.payload ?? Data())
    }

    /// Tells a change that can never be saved from a server that is having a bad
    /// moment. When in doubt it is the server, and the change is kept and retried.
    nonisolated static func meaning(of error: PostgrestError, in table: SyncTable) -> any Error {
        let code = error.code ?? ""
        if code == "23503" { return table.belongsToHabit ? SyncError.habitGone : error }
        // Invalid data, broken constraints, and rows that belong to someone else.
        let isRefused = code.count == 5 && (code.hasPrefix("22") || code.hasPrefix("23")) || code == "42501"
        return isRefused ? SyncError.rejected("\(code): \(error.message)") : error
    }
}

import AuthenticationServices
import CryptoKit
import Foundation
import Observation

/// Signing in, signing out, and what happens to the habits when somebody does.
@MainActor
@Observable
final class AccountModel {
    enum Phase: Equatable {
        /// Never signed in; everything stays on this device.
        case guest
        case signedIn(Account)
        /// Was signed in, but the session ended. The habits are still here.
        case expired
    }

    let syncer: Syncer

    /// Somebody made an account here, just now.
    @ObservationIgnored var madeAccount: (() -> Void)?
    @ObservationIgnored private let service: any AccountService
    @ObservationIgnored private let store: SyncStore

    init(service: any AccountService, store: SyncStore, syncer: Syncer) {
        self.service = service
        self.store = store
        self.syncer = syncer
    }

    var phase: Phase {
        // Sessions end while syncing, so look again whenever that has news.
        _ = syncer.status
        if let account = service.current { return .signedIn(account) }
        return (try? store.owner()) == nil ? .guest : .expired
    }

    /// Call when the app opens or comes back.
    func resume() {
        if phase != .guest { syncer.start(fetching: true) }
    }

    // MARK: Signing in

    func sendCode(to email: String) async throws {
        try await service.sendCode(to: email)
    }

    func signIn(email: String, code: String) async throws {
        try await accept(service.signIn(email: email, code: code))
    }

    func signIn(with apple: ASAuthorizationAppleIDCredential, nonce: String) async throws {
        guard let token = apple.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else {
            throw AccountError.unknown
        }
        try await accept(service.signInWithApple(idToken: token, nonce: nonce))
    }

    /// Brings the account's habits here, and the ones from here to the account.
    func fetchHabits() async throws {
        do {
            try await syncer.sync()
        } catch {
            throw error is URLError ? AccountError.offline : AccountError.unknown
        }
    }

    private func accept(_ account: Account) async throws {
        // Habits stay with the person who made them.
        if let owner = try store.owner(), owner != account.id {
            await service.signOut()
            throw AccountError.otherAccount
        }
        if account.isNew { madeAccount?() }
    }

    // MARK: Leaving

    /// How many changes exist only on this device, after trying to send them.
    func unsavedChanges() async throws -> Int {
        try? await syncer.sync()
        return try store.pendingCount()
    }

    /// Removes the account and its habits from this device only.
    func signOut() async throws {
        syncer.stop()
        await service.signOut()
        try store.erase()
    }

    /// Removes the account and its habits everywhere.
    func deleteAccount(appleCode: String? = nil) async throws {
        syncer.stop()
        do {
            try await service.deleteAccount(appleCode: appleCode)
        } catch {
            syncer.start()
            throw error
        }
        try await signOut()
    }
}

/// Proves that an answer from Apple belongs to the question we asked: Apple gets
/// the hash, and Supabase checks it against the original.
struct AppleNonce {
    let value = (0..<4).map { _ in String(UInt64.random(in: .min ... .max), radix: 36) }.joined()

    var hash: String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

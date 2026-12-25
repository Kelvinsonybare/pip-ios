import Foundation

struct Account: Equatable, Sendable {
    let id: UUID
    let email: String?
    /// Made just now, rather than returned to.
    var isNew = false
    /// Then Apple has to hear about it when the account is deleted.
    var usesApple = false

    /// Apple can stand in for an address that the user chose to hide; that one
    /// would mean nothing to them.
    var label: String {
        guard let email, !email.isEmpty, !email.hasSuffix("@privaterelay.appleid.com") else {
            return "Signed in with Apple"
        }
        return email
    }
}

/// Signing in and out.
@MainActor
protocol AccountService: Sendable {
    /// Whoever signed in last on this device, also when offline.
    var current: Account? { get }
    /// Emails a code that signs the person in, creating the account if needed.
    func sendCode(to email: String) async throws
    func signIn(email: String, code: String) async throws -> Account
    func signInWithApple(idToken: String, nonce: String) async throws -> Account
    func signOut() async
    /// Removes the account and everything in it from the server. Cannot be undone.
    /// - Parameter appleCode: a fresh one from Apple, for somebody who signs in with them.
    func deleteAccount(appleCode: String?) async throws
}

enum AccountError: Error, Equatable {
    case offline, badEmail, badCode, tooMany, otherAccount, unknown

    var message: String {
        switch self {
        case .offline: "You seem to be offline. Try again once you're connected."
        case .badEmail: "That email address doesn't look right."
        case .badCode: "That code didn't work. Check it, or get a new one."
        case .tooMany: "That was a lot of tries. Give it a minute."
        case .otherAccount: "The habits on this iPhone belong to another account. Sign in with that one."
        case .unknown: "Something went wrong. Please try again."
        }
    }
}

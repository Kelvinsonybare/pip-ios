import Foundation

/// The signed-in user's data on the server.
@MainActor
protocol SyncRemote: Sendable {
    /// Who the changes will be saved for.
    func userID() async throws -> UUID
    /// Sends changes that share a table and a kind. Must be safe to repeat.
    func send(_ changes: [PendingChange]) async throws
    func fetchAll() async throws -> AccountData
}

/// Anything else that is thrown means "not now": try again later.
enum SyncError: Error, Equatable {
    case signedOut
    /// The habits on this device belong to somebody else.
    case otherAccount
    /// The habit was deleted on another device.
    case habitGone
    /// The server understood the change and will not take it.
    case rejected(String)
}

/// A queued operation, detached from the database.
struct PendingChange: Identifiable, Equatable, Sendable {
    let id: UUID
    let table: SyncTable
    let kind: SyncKind
    let rowID: UUID
    let habitID: UUID
    let payload: Data?
}

import Foundation
import Observation

/// Keeps the device and the account the same: sends what is queued, then takes
/// over what changed elsewhere. Works in the background and never blocks a tap.
@MainActor
@Observable
final class Syncer {
    enum Status: Equatable {
        case syncing
        /// The server has confirmed everything.
        case saved
        /// Safe on the device; the server could not be reached or would not take it.
        case waiting(Int)
        /// The session ended. Nothing is lost, but somebody has to sign in again.
        case signedOut
    }

    private(set) var status = Status.saved

    @ObservationIgnored private let store: SyncStore
    @ObservationIgnored private let remote: any SyncRemote
    @ObservationIgnored private let events: AppEventBus
    @ObservationIgnored private let retryDelay: Duration
    @ObservationIgnored private var task: Task<Void, any Error>?
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private var failures = 0
    /// Something happened while a sync was already on its way.
    @ObservationIgnored private var again = false
    @ObservationIgnored private var shouldFetch = false

    init(store: SyncStore, remote: any SyncRemote, events: AppEventBus, retryDelay: Duration = .seconds(5)) {
        self.store = store
        self.remote = remote
        self.events = events
        self.retryDelay = retryDelay
        let stream = events.events()
        // Ends by itself once the syncer is gone.
        Task { [weak self] in
            for await event in stream where event != .habitsSynced {
                guard let self else { return }
                // Before signing in there is nobody to send it to.
                if (try? self.store.owner()) != nil { self.start() }
            }
        }
    }

    /// Syncs soon. Also looks for changes from other devices if `fetching`.
    func start(fetching: Bool = false) {
        if fetching { shouldFetch = true }
        guard task == nil else {
            again = true
            return
        }
        retry?.cancel()
        status = .syncing
        task = Task {
            do {
                repeat {
                    again = false
                    try await run()
                } while again
                try finish(nil)
            } catch {
                // Whoever cancelled has moved on; leave their state alone.
                if Task.isCancelled { throw CancellationError() }
                try finish(error)
                throw error
            }
        }
    }

    /// Syncs now, in both directions, and reports how it went.
    func sync() async throws {
        stop()
        start(fetching: true)
        try await task?.value
    }

    func stop() {
        task?.cancel()
        task = nil
        retry?.cancel()
        again = false
    }

    // MARK: One round

    private func run() async throws {
        let userID = try await remote.userID()
        try Task.checkCancellation()
        switch try store.owner() {
        case nil:
            let data = try await remote.fetchAll()
            try Task.checkCancellation()
            try store.adopt(for: userID, joining: data)
            events.publish(.habitsSynced)
        case userID:
            break
        default:
            throw SyncError.otherAccount
        }

        var blocked: Set<UUID> = []
        while true {
            let batch = try store.nextBatch(skipping: blocked)
            if batch.isEmpty { break }
            try await send(batch, &blocked)
        }

        if shouldFetch {
            let data = try await remote.fetchAll()
            try Task.checkCancellation()
            shouldFetch = false
            if try store.apply(data) { events.publish(.habitsSynced) }
        }
    }

    private func send(_ batch: [PendingChange], _ blocked: inout Set<UUID>) async throws {
        do {
            try await remote.send(batch)
            try Task.checkCancellation()
            try store.finish(batch)
        } catch let error as SyncError where error != .signedOut {
            try Task.checkCancellation()
            // One bad row fails a whole request, so find out which one it is.
            if batch.count > 1 {
                for change in batch where !blocked.contains(change.habitID) { try await send([change], &blocked) }
            } else if error == .habitGone {
                try store.finish(batch)
            } else {
                blocked.insert(batch[0].rowID)
                try store.markFailed(batch[0], "\(error)")
            }
        }
    }

    private func finish(_ error: (any Error)?) throws {
        task = nil
        let pending = try store.pendingCount()
        if error == nil && pending == 0 {
            failures = 0
            status = .saved
            return
        }
        guard error as? SyncError != .signedOut else {
            status = .signedOut
            return
        }
        status = .waiting(pending)
        guard error as? SyncError != .otherAccount else { return }
        // 5 seconds, then 10, 20 … up to about 5 minutes.
        let delay = retryDelay * (1 << min(failures, 6))
        failures += 1
        retry = Task { [weak self] in
            try? await Task.sleep(for: delay)
            if !Task.isCancelled { self?.start() }
        }
    }
}

import Foundation

/// Something that happened in the app. Published only after it has been safely
/// stored, so whoever reacts (Pip, for one) never celebrates a failed save.
enum AppEvent: Equatable, Sendable {
    case habitCreated(habitID: UUID)
    case habitUpdated(habitID: UUID)
    case habitDeleted(habitID: UUID)
    case habitStarted(habitID: UUID, kind: HabitStart.Kind)
    /// The small first step is over. Says nothing about the habit being done.
    case habitStartFinished(habitID: UUID, completedStartAction: Bool)
    /// The amount changed without crossing the day's goal.
    case habitProgressed(habitID: UUID, day: LocalDay, value: Int)
    case habitCompleted(habitID: UUID, day: LocalDay)
    case habitCompletionUndone(habitID: UUID, day: LocalDay)
    case checkedIn(day: LocalDay, energy: Energy)
    case badgeEarned(Badge)
    /// Their name, or what Pip wears.
    case profileChanged
    /// Changes made on another device have arrived.
    case habitsSynced
}

/// Lets features and the companion communicate without knowing each other.
@MainActor
final class AppEventBus {
    private var subscribers: [UUID: AsyncStream<AppEvent>.Continuation] = [:]

    /// Each call returns an independent stream of the events from now on.
    func events() -> AsyncStream<AppEvent> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<AppEvent>.makeStream()
        subscribers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.subscribers[id] = nil }
        }
        return stream
    }

    func publish(_ event: AppEvent) {
        for continuation in subscribers.values { continuation.yield(event) }
    }
}

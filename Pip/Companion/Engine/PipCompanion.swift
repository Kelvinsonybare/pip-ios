import Foundation
import Observation

/// What Pip is doing right now.
enum PipMood: Equatable, Sendable {
    case calm, waving, curious, happy, celebrating
}

/// Decides how Pip reacts. Hears about the app only through its events, and
/// knows nothing about storage or the backend.
@MainActor
@Observable
final class PipCompanion {
    private(set) var mood = PipMood.waving
    private(set) var line = ""
    /// Goes up with every reaction, so views can add a hop.
    private(set) var hops = 0

    @ObservationIgnored private let habit: (UUID) -> Habit?
    @ObservationIgnored private var settling: Task<Void, Never>?
    @ObservationIgnored private var tickles = 0
    @ObservationIgnored private var lookingAt: UUID?

    /// - Parameter habit: looks up the habit that an event is about.
    init(events: AppEventBus, habit: @escaping (UUID) -> Habit?) {
        self.habit = habit
        let stream = events.events()
        // Ends by itself once Pip is gone.
        Task { [weak self] in
            for await event in stream {
                guard let self else { return }
                self.react(to: event)
            }
        }
    }

    func react(to event: AppEvent) {
        switch event {
        case .habitProgressed(let id, _, _):
            // Going past the goal must not cut the celebration short.
            guard mood != .celebrating, let habit = habit(id) else { return }
            show(.happy, PipDialogue.progress(habit), for: .seconds(1.6))
        case .habitCompleted(let id, _):
            guard let habit = habit(id) else { return }
            show(.celebrating, PipDialogue.done(habit), for: .seconds(2.6))
        case .habitCompletionUndone:
            show(.calm, PipDialogue.undone, for: .seconds(1.6))
        case .habitStarted, .habitCreated, .habitUpdated, .habitDeleted, .habitsSynced:
            break
        }
    }

    /// Talks about the habit in view. Coming back to the same one leaves the last
    /// thing Pip said in place.
    func look(at habit: Habit, isDone: Bool) {
        guard habit.id != lookingAt else { return }
        lookingAt = habit.id
        line = isDone ? PipDialogue.done(habit) : PipDialogue.invitation(habit)
    }

    /// Greets a habit that was just made.
    func meet(_ habit: Habit) {
        lookingAt = habit.id
        show(.happy, PipDialogue.met, for: .seconds(1.8))
    }

    /// There is nothing to do today.
    func rest() {
        lookingAt = nil
        line = PipDialogue.dayOff
    }

    func tickle() {
        tickles += 1
        guard mood != .celebrating else { return }
        show(.happy, PipDialogue.tickled(tickles), for: .seconds(1.8))
    }

    /// Reacts, then goes back to waving. The line stays until there is a new one.
    private func show(_ mood: PipMood, _ line: String, for duration: Duration) {
        self.mood = mood
        self.line = line
        hops += 1
        settling?.cancel()
        settling = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.mood = .waving
            self?.settling = nil
        }
    }
}

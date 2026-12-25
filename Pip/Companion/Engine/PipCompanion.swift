import Foundation
import Observation

/// What Pip is doing right now.
enum PipMood: Equatable, Sendable {
    case calm, waving, curious, comforting, starting, happy, celebrating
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
    @ObservationIgnored private let pause: @MainActor (Duration) async -> Void
    /// What Pip goes back to after a reaction.
    @ObservationIgnored private var resting = PipMood.waving
    @ObservationIgnored private var settling: Task<Void, Never>?
    @ObservationIgnored private var tickles = 0
    @ObservationIgnored private var lookingAt: UUID?

    /// - Parameters:
    ///   - habit: looks up the habit that an event is about.
    ///   - pause: waits for a reaction to end.
    init(
        events: AppEventBus, pause: @escaping @MainActor (Duration) async -> Void = { try? await Task.sleep(for: $0) },
        habit: @escaping (UUID) -> Habit?
    ) {
        self.habit = habit
        self.pause = pause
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
        case .habitStarted(_, let kind):
            // Then keeps the user company, without fuss.
            if kind == .twoMinute { resting = .calm }
            // Starting something else must not cut a celebration short either.
            guard mood != .celebrating else { return }
            show(.starting, PipDialogue.starting, for: .seconds(2.2))
        case .habitStartFinished(_, let didStep):
            resting = .waving
            guard mood != .celebrating else { return }
            show(didStep ? .happy : .calm, didStep ? PipDialogue.begun : PipDialogue.stopped, for: .seconds(2.2))
        case .checkedIn, .habitCreated, .habitUpdated, .habitDeleted, .habitsSynced:
            break
        }
    }

    /// Talks about the habit in view. Coming back to the same one leaves the last
    /// thing Pip said in place.
    func look(at habit: Habit, isDone: Bool) {
        settleDown()
        guard habit.id != lookingAt else { return }
        lookingAt = habit.id
        line = isDone ? PipDialogue.done(habit) : PipDialogue.invitation(habit)
    }

    /// Suggests beginning with something small.
    func offerStart() {
        settleDown()
        line = PipDialogue.offer
    }

    /// The offer was not for now, so back to other things.
    func withdraw() { lookingAt = nil }

    /// Halfway through the two minutes.
    func encourage() { show(.happy, PipDialogue.halfway, for: .seconds(2)) }

    /// Somebody has been away.
    func welcomeBack() {
        settleDown()
        lookingAt = nil
        show(.comforting, PipDialogue.welcomeBack, for: .seconds(5))
    }

    /// Goes along with whatever somebody makes of the day.
    func agree(_ energy: Energy, about habit: Habit?) {
        lookingAt = habit?.id
        show(energy == .ready ? .happy : .comforting, PipDialogue.plan(energy), for: .seconds(2.6))
    }

    /// Looks at what they did together.
    func lookBack(_ trend: History.Trend) {
        settleDown()
        lookingAt = nil
        line = PipDialogue.lookBack(trend)
    }

    /// Greets a habit that was just made.
    func meet(_ habit: Habit) {
        lookingAt = habit.id
        show(.happy, PipDialogue.met, for: .seconds(1.8))
    }

    /// There is nothing to do today.
    func rest() {
        settleDown()
        lookingAt = nil
        line = PipDialogue.dayOff
    }

    func tickle() {
        tickles += 1
        guard mood != .celebrating else { return }
        show(.happy, PipDialogue.tickled(tickles), for: .seconds(1.8))
    }

    /// Nothing is being timed any more, however it ended.
    private func settleDown() {
        resting = .waving
        if settling == nil { mood = resting }
    }

    /// Reacts, then goes back to resting. The line stays until there is a new one.
    private func show(_ mood: PipMood, _ line: String, for duration: Duration) {
        self.mood = mood
        self.line = line
        hops += 1
        settling?.cancel()
        settling = Task { [weak self, pause] in
            await pause(duration)
            guard !Task.isCancelled else { return }
            guard let self else { return }
            self.mood = self.resting
            self.settling = nil
        }
    }
}

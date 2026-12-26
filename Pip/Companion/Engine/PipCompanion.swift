import Foundation
import Observation

/// What Pip is doing right now.
enum PipMood: CaseIterable, Equatable, Sendable {
    /// Breathing, looking around.
    case idle
    case greeting, curious, thinking, encouraging, starting, happy, celebrating, comforting
    /// Eyes closed. The day is done, or nobody has been here for a while.
    case resting
}

/// Decides how Pip reacts. Hears about the app only through its events, and
/// knows nothing about storage or the backend.
@MainActor
@Observable
final class PipCompanion {
    /// A reaction is only cut short by one that matters as much, or more.
    private enum Priority: Int, Comparable {
        case ambient, greeting, starting, finishing, milestone
        static func < (a: Priority, b: Priority) -> Bool { a.rawValue < b.rawValue }
    }

    /// What Pip may want to know about the app.
    struct Surroundings {
        var habit: (UUID) -> Habit? = { _ in nil }
        /// The smallest way into a habit.
        var firstStep: (Habit) -> StartAction = { StartAction.of($0) }
        /// Whether that was the last thing for today, out of more than one.
        var isDayDone: () -> Bool = { false }
    }

    private(set) var mood = PipMood.idle
    private(set) var line = ""
    /// Goes up with every reaction, so views can add a hop.
    private(set) var hops = 0
    /// Goes up with every milestone.
    private(set) var cheers = 0

    /// Called whenever somebody taps Pip.
    @ObservationIgnored var tapped: (() -> Void)?
    @ObservationIgnored private let around: Surroundings
    @ObservationIgnored private let pause: @MainActor (Duration) async -> Void
    /// What Pip goes back to after a reaction.
    @ObservationIgnored private var posture = PipMood.idle
    @ObservationIgnored private var mayNap = false
    /// Of the reaction that is going on.
    @ObservationIgnored private var priority: Priority?
    /// What Pip says after it, instead of keeping the last line.
    @ObservationIgnored private var nextLine: String?
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private var taps = 0
    /// The habit in view, for when Pip is tapped.
    @ObservationIgnored private var subject: (habit: Habit, isDone: Bool)?

    /// - Parameter pause: waits for a reaction to end.
    init(
        events: AppEventBus, around: Surroundings,
        pause: @escaping @MainActor (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.around = around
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
            guard let habit = around.habit(id) else { return }
            show(.happy, PipDialogue.progress(habit), for: .seconds(1.6), .starting)
        case .habitCompleted(let id, _):
            guard let habit = around.habit(id) else { return }
            if around.isDayDone() {
                show(.celebrating, PipDialogue.allDone, for: .seconds(3.4), .milestone)
            } else {
                show(.happy, PipDialogue.done(habit), for: .seconds(2.6), .finishing)
            }
        case .badgeEarned(let badge):
            show(.celebrating, PipDialogue.earned(badge), for: .seconds(3.4), .milestone)
        case .habitCompletionUndone:
            // Whatever was being celebrated is off.
            priority = nil
            show(.idle, PipDialogue.undone, for: .seconds(1.6), .ambient)
        case .habitStarted(_, let kind):
            // Then keeps the user company, without fuss.
            if kind == .twoMinute { posture = .idle }
            show(.starting, PipDialogue.starting, for: .seconds(2.2), .starting)
        case .habitStartFinished(_, let didStep):
            posture = .idle
            show(
                didStep ? .happy : .idle, didStep ? PipDialogue.begun : PipDialogue.stopped, for: .seconds(2.2), .starting)
        case .checkedIn, .habitCreated, .habitUpdated, .habitDeleted, .profileChanged, .habitsSynced:
            break
        }
    }

    // MARK: Where Pip is

    /// How Pip holds themselves on this screen while nothing happens.
    /// - Parameter mayNap: whether Pip can fall asleep when nobody does anything.
    func settle(into posture: PipMood, mayNap: Bool = false) {
        self.posture = posture
        self.mayNap = mayNap
        if priority == nil { rest() }
    }

    /// Talks about the habit in view. Coming back to the same one leaves the last
    /// thing Pip said in place.
    func look(at habit: Habit, isDone: Bool) {
        let isNew = habit.id != subject?.habit.id
        subject = (habit, isDone)
        if priority == nil { rest() }
        if isNew { say(isDone ? PipDialogue.done(habit) : PipDialogue.invitation(habit)) }
    }

    /// There is nothing to do today.
    func enjoyDayOff() {
        subject = nil
        say(PipDialogue.dayOff)
    }

    /// Suggests beginning with something small.
    func offerStart() {
        subject = nil
        say(PipDialogue.offer)
    }

    /// Looks at what they did together.
    func lookBack(_ trend: History.Trend) {
        subject = nil
        say(PipDialogue.lookBack(trend))
    }

    /// Keeps the time while somebody is busy.
    func keepTime() { say(PipDialogue.timing) }

    /// At what the two of them did together.
    func lookAtUs() { say(PipDialogue.together) }

    // MARK: Moments

    /// Somebody opened the app. Afterwards Pip goes on with what they were saying.
    func greet(_ name: String, at time: TimeOfDay) {
        show(.greeting, PipDialogue.greeting(name, at: time), for: .seconds(4), .greeting, then: nextLine ?? line)
    }

    /// Halfway through the two minutes.
    func encourage() { show(.happy, PipDialogue.halfway, for: .seconds(2), .starting) }

    /// Somebody has been away.
    func welcomeBack() {
        subject = nil
        show(.comforting, PipDialogue.welcomeBack, for: .seconds(5), .greeting)
    }

    /// Goes along with whatever somebody makes of the day.
    func agree(_ energy: Energy, about habit: Habit?) {
        subject = habit.map { ($0, false) }
        show(energy == .ready ? .happy : .comforting, PipDialogue.plan(energy), for: .seconds(2.6), .greeting)
    }

    /// Greets a habit that was just made.
    func meet(_ habit: Habit) {
        subject = (habit, false)
        show(.happy, PipDialogue.met, for: .seconds(1.8), .greeting)
    }

    /// Something new to wear.
    func dressUp() { show(.happy, PipDialogue.newCoat, for: .seconds(2.2), .greeting) }

    /// The first thing somebody ever hears.
    func sayHello() {
        show(.greeting, PipDialogue.introduction(0), for: .seconds(2.4), .ambient)
        taps = 1
    }

    /// Tells a little about themselves, a bit more with every tap.
    func introduce() {
        tapped?()
        show(.greeting, PipDialogue.introduction(taps), for: .seconds(2.4), .ambient)
        taps += 1
    }

    /// Has an idea for the habit in view, or cheers for it once more. After that
    /// it is just a tickle.
    func tap() {
        tapped?()
        // Whoever taps has seen the greeting.
        if priority == .greeting { priority = .ambient }
        defer { taps += 1 }
        guard taps % 3 == 0, let subject else {
            return show(.happy, PipDialogue.tickled(taps % 3 + 1), for: .seconds(1.8), .ambient)
        }
        if subject.isDone {
            show(.celebrating, PipDialogue.replay, for: .seconds(2.6), .ambient)
        } else {
            let idea = PipDialogue.suggestion(around.firstStep(subject.habit))
            show(.encouraging, idea, for: .seconds(3), .ambient)
        }
    }

    // MARK: Taking turns

    /// Not at the cost of a reaction: then it comes afterwards.
    private func say(_ line: String) {
        if priority == .greeting { nextLine = line } else { self.line = line }
    }

    /// Reacts, then goes back to resting. The line stays until there is a new one.
    private func show(
        _ mood: PipMood, _ line: String, for duration: Duration, _ priority: Priority, then next: String? = nil
    ) {
        if let current = self.priority, current > priority { return }
        self.priority = priority
        self.mood = mood
        self.line = line
        nextLine = next.flatMap { $0.isEmpty ? nil : $0 }
        hops += 1
        if mood == .celebrating { cheers += 1 }
        wait(duration) { $0.rest() }
    }

    private func rest() {
        priority = nil
        mood = posture
        if let nextLine { line = nextLine }
        nextLine = nil
        waiting?.cancel()
        guard mayNap, posture == .idle else { return }
        wait(.seconds(60)) { $0.mood = .resting }
    }

    private func wait(_ duration: Duration, then act: @escaping @MainActor (PipCompanion) -> Void) {
        waiting?.cancel()
        waiting = Task { [weak self, pause] in
            await pause(duration)
            guard !Task.isCancelled, let self else { return }
            act(self)
        }
    }
}

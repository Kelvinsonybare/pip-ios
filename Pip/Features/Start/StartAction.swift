import Foundation

/// A first action small enough to begin without thinking about it. Doing it is
/// not doing the habit.
struct StartAction: Equatable, Sendable {
    let title: String
    /// Whether two minutes on a clock help. Nobody needs them for a sip of water.
    let isTimed: Bool

    /// What somebody chose themselves, or else what Pip suggests.
    static func of(_ habit: Habit, chosen: String? = nil) -> StartAction {
        if let chosen { return StartAction(title: chosen, isTimed: true) }
        return suggestion(name: habit.name, goal: habit.goal)
    }

    static func suggestion(name: String, goal: HabitGoal) -> StartAction {
        let words = Set(name.lowercased().split { !$0.isLetter }.map(String.init))
        for (known, action) in byName where !words.isDisjoint(with: known) { return action.fitted(to: goal) }
        guard case .amount(_, let unit) = goal else { return minutes }
        let action: StartAction = switch unit {
        case "Pages": read
        case "Glasses": sip
        case "Steps": shoes
        default: minutes
        }
        return action.fitted(to: goal)
    }

    private static let sip = StartAction(title: "Take one sip", isTimed: false)
    private static let shoes = StartAction(title: "Put your shoes on", isTimed: false)
    private static let breath = StartAction(title: "Take one deep breath", isTimed: false)
    private static let read = StartAction(title: "Read one page", isTimed: true)
    private static let write = StartAction(title: "Write one sentence", isTimed: true)
    private static let sit = StartAction(title: "Sit quietly for two minutes", isTimed: true)
    private static let minutes = StartAction(title: "Give it two minutes", isTimed: true)

    private static let byName: [(Set<String>, StartAction)] = [
        (["water", "drink", "hydrate"], sip),
        (["walk", "walking", "run", "running", "jog", "jogging"], shoes),
        (["read", "reading", "book", "books"], read),
        (["journal", "journaling", "write", "writing", "diary"], write),
        (["study", "studying", "homework", "revise", "learn"], StartAction(title: "Open your notes", isTimed: true)),
        (["clean", "cleaning", "tidy", "tidying"], StartAction(title: "Put away three things", isTimed: true)),
        (["meditate", "meditation", "breathe", "breathing"], sit),
        (["call", "phone"], StartAction(title: "Find their number", isTimed: false)),
        (["sleep", "bed", "bedtime", "night"], StartAction(title: "Put your phone down", isTimed: false)),
        (["plan", "planning", "todo"], StartAction(title: "Jot down one thing", isTimed: false)),
        (["spending", "money", "budget", "saving", "savings"], StartAction(title: "Note one thing", isTimed: false)),
        (["friend", "friends", "hi", "hello", "message"], StartAction(title: "Pick one person", isTimed: false)),
        (["thanks", "gratitude", "grateful"], StartAction(title: "Find one good thing", isTimed: false)),
        (["words", "vocabulary", "language"], StartAction(title: "Learn one word", isTimed: false)),
        (["exercise", "workout", "gym", "stretch", "stretching", "yoga", "train", "training"],
         StartAction(title: "Move for two minutes", isTimed: true)),
    ]

    /// Always smaller than the habit itself.
    private func fitted(to goal: HabitGoal) -> StartAction {
        guard case .amount(let target, let unit) = goal else { return self }
        switch self {
        case Self.read where target == 1: return StartAction(title: "Read one line", isTimed: false)
        case Self.write where target == 1: return StartAction(title: "Write one word", isTimed: false)
        case Self.sit where unit == "Minutes" && target <= 2: return Self.breath
        default: return self
        }
    }
}

/// The two minutes. Goes by the time of day, so it is still right after the app
/// was in the background.
struct StartTimer: Equatable, Sendable {
    static let twoMinutes: TimeInterval = {
        #if DEBUG
        // UI tests don't wait that long.
        if CommandLine.arguments.contains("-pip-quick") { return 20 }
        #endif
        return 120
    }()

    let started: Date
    var length = StartTimer.twoMinutes

    func elapsed(at now: Date) -> TimeInterval { min(max(now.timeIntervalSince(started), 0), length) }
    func remaining(at now: Date) -> TimeInterval { length - elapsed(at: now) }
    /// 0 to 1.
    func progress(at now: Date) -> Double { elapsed(at: now) / length }
}

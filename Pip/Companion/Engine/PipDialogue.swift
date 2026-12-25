/// What Pip says. Short enough for the bubble, never about what was missed.
enum PipDialogue {
    static let undone = "No problem"
    static let met = "Ooh, a new one"
    static let dayOff = "Just us today"
    static let offer = "Let's make it tiny"
    static let starting = "Here we go!"
    static let halfway = "Look at you go"
    static let begun = "The hard bit's done"
    static let stopped = "Trying counts"
    static let welcomeBack = "There you are!"
    static let motto = "A little is still a lot"

    static func invitation(_ habit: Habit) -> String {
        guard habit.isSuggested else { return pick(["Shall we?", "Just a little?", "Got a minute?"], for: habit) }
        return switch HabitTheme(category: habit.category) {
        case .water: "I'm thirsty"
        case .slate: "Shall we?"
        case .violet: "Just one bit?"
        case .green: "Got a minute?"
        case .peach: "Deep breath?"
        }
    }

    static func progress(_ habit: Habit) -> String {
        guard habit.isSuggested else { return pick(["Nice one", "Look at us go", "Ooh, go on"], for: habit) }
        return switch HabitTheme(category: habit.category) {
        case .water: "Ahh, better"
        case .slate: "Look at us go"
        case .violet: "Ooh, go on"
        case .green: "That was nice"
        case .peach: "So calm"
        }
    }

    static func done(_ habit: Habit) -> String {
        guard habit.isSuggested else { return pick(["We did it!", "Clever us!"], for: habit) }
        return switch HabitTheme(category: habit.category) {
        case .water: "All topped up!"
        case .slate: "We did it!"
        case .violet: "Clever us!"
        case .green: "Heart's full!"
        case .peach: "Floating!"
        }
    }

    /// What to do with the day, never how somebody feels.
    static func plan(_ energy: Energy) -> String {
        switch energy {
        case .ready: "Let's go!"
        case .slow: "Slow is good"
        case .overwhelmed: "Just this one"
        case .lowMotivation: offer
        }
    }

    /// Only ever compares when that is good news.
    static func lookBack(_ trend: History.Trend) -> String {
        switch trend {
        case .fresh: "We start here"
        case .steady: "It adds up"
        case .more: "Even more!"
        }
    }

    static func tickled(_ count: Int) -> String {
        let lines = ["Hee, that tickles", "Hello, you", "Right here"]
        return lines[(count - 1) % lines.count]
    }

    /// The same line for the same habit, every time.
    private static func pick(_ lines: [String], for habit: Habit) -> String {
        lines[habit.name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % lines.count]
    }
}

private extension Habit {
    /// Only then does Pip know what it is about; somebody's own habit in the same
    /// category may have nothing to do with being thirsty.
    var isSuggested: Bool { HabitSuggestion.all.contains { $0.name == name && $0.category == category } }
}

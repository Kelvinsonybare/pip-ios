/// What Pip says. Short enough for the bubble, never about what was missed.
enum PipDialogue {
    static let undone = "No problem"

    static func invitation(_ habit: Habit) -> String {
        switch HabitTheme(category: habit.category) {
        case .water: "I'm thirsty"
        case .slate: "Shall we?"
        case .violet: "Just one bit?"
        case .green: "Got a minute?"
        case .peach: "Deep breath?"
        }
    }

    static func progress(_ habit: Habit) -> String {
        switch HabitTheme(category: habit.category) {
        case .water: "Ahh, better"
        case .slate: "Look at us go"
        case .violet: "Ooh, go on"
        case .green: "That was nice"
        case .peach: "So calm"
        }
    }

    static func done(_ habit: Habit) -> String {
        switch HabitTheme(category: habit.category) {
        case .water: "All topped up!"
        case .slate: "We did it!"
        case .violet: "Clever us!"
        case .green: "Heart's full!"
        case .peach: "Floating!"
        }
    }

    static func tickled(_ count: Int) -> String {
        let lines = ["Hee, that tickles", "Hello, you", "Right here"]
        return lines[(count - 1) % lines.count]
    }
}

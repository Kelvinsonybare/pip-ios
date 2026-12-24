import Foundation

struct HabitSuggestion: Identifiable, Hashable, Sendable {
    let name: String
    let category: String
    let icon: String
    let goal: HabitGoal

    var id: String { name }

    static let all = [
        HabitSuggestion(name: "Water", category: "Health & Wellness", icon: "💧", goal: .amount(6, unit: "Glasses")),
        HabitSuggestion(name: "Walk", category: "Fitness", icon: "👟", goal: .amount(3_000, unit: "Steps")),
        HabitSuggestion(name: "Read", category: "Learning", icon: "📖", goal: .amount(10, unit: "Pages")),
        HabitSuggestion(name: "Call home", category: "Lifestyle", icon: "📞", goal: .amount(5, unit: "Minutes")),
        HabitSuggestion(name: "Breathe", category: "Mindfulness", icon: "🌬️", goal: .amount(2, unit: "Minutes")),
        HabitSuggestion(name: "Journal", category: "Personal Growth", icon: "✏️", goal: .amount(1, unit: "Sentence")),
    ]

    func habit(startingOn day: LocalDay, createdAt: Date = .now) -> Habit {
        Habit(
            name: name, category: category, icon: icon, goal: goal, startDate: day,
            createdAt: createdAt)
    }
}

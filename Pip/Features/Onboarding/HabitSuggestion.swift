import Foundation

struct HabitSuggestion: Identifiable, Hashable, Sendable {
    let name: String
    let category: String
    let icon: String
    let goal: HabitGoal

    var id: String { name }

    /// The ones that Pip has words of their own for.
    static let classics = [
        HabitSuggestion(name: "Water", category: "Health & Wellness", icon: "💧", goal: .amount(6, unit: "Glasses")),
        HabitSuggestion(name: "Walk", category: "Fitness", icon: "👟", goal: .amount(3_000, unit: "Steps")),
        HabitSuggestion(name: "Read", category: "Learning", icon: "📖", goal: .amount(10, unit: "Pages")),
        HabitSuggestion(name: "Call home", category: "Lifestyle", icon: "📞", goal: .amount(5, unit: "Minutes")),
        HabitSuggestion(name: "Breathe", category: "Mindfulness", icon: "🌬️", goal: .amount(2, unit: "Minutes")),
        HabitSuggestion(name: "Journal", category: "Personal Growth", icon: "✏️", goal: .amount(1, unit: "Sentence")),
    ]

    static let all = classics + [
        HabitSuggestion(name: "Early night", category: "Health & Wellness", icon: "🌙", goal: .once),
        HabitSuggestion(name: "Stretch", category: "Fitness", icon: "🤸", goal: .amount(5, unit: "Minutes")),
        HabitSuggestion(name: "New words", category: "Learning", icon: "💬", goal: .amount(5, unit: "Words")),
        HabitSuggestion(name: "Tidy up", category: "Productivity", icon: "🧺", goal: .amount(5, unit: "Minutes")),
        HabitSuggestion(name: "Plan ahead", category: "Productivity", icon: "🗒️", goal: .once),
        HabitSuggestion(name: "Spending", category: "Finance", icon: "💰", goal: .once),
        HabitSuggestion(name: "Say hi", category: "Lifestyle", icon: "👋", goal: .once),
        HabitSuggestion(name: "Meditate", category: "Mindfulness", icon: "🧘", goal: .amount(5, unit: "Minutes")),
        HabitSuggestion(name: "Say thanks", category: "Personal Growth", icon: "🙏", goal: .once),
    ]

    /// All of them, the ones that suit first.
    static func suiting(_ aims: Set<Aim>) -> [HabitSuggestion] {
        let categories = aims.reduce(into: Set<String>()) { $0.formUnion($1.categories) }
        return all.filter { categories.contains($0.category) } + all.filter { !categories.contains($0.category) }
    }

    func habit(
        startingOn day: LocalDay, createdAt: Date = .now, frequency: HabitFrequency = .daily, reminder: TimeOfDay? = nil
    ) -> Habit {
        Habit(
            name: name, category: category, icon: icon, goal: goal, frequency: frequency,
            reminderTime: reminder?.description, startDate: day, createdAt: createdAt)
    }
}

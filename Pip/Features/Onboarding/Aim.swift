import Foundation

/// What somebody would like more of. Only decides which habits Pip suggests
/// first; it is not kept.
enum Aim: String, CaseIterable, Sendable {
    case energy, calm, learning, order, people, growth

    var title: String {
        switch self {
        case .energy: "More energy"
        case .calm: "Some calm"
        case .learning: "Learn things"
        case .order: "Get things done"
        case .people: "Time together"
        case .growth: "Know myself"
        }
    }

    var categories: Set<String> {
        switch self {
        case .energy: ["Health & Wellness", "Fitness"]
        case .calm: ["Mindfulness"]
        case .learning: ["Learning"]
        case .order: ["Productivity", "Finance"]
        case .people: ["Lifestyle"]
        case .growth: ["Personal Growth"]
        }
    }

    var theme: HabitTheme {
        switch self {
        case .energy: .water
        case .calm: .peach
        case .learning: .violet
        case .order: .slate
        case .people: .green
        case .growth: .water
        }
    }
}

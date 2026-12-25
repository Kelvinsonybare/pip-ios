import Foundation

enum HabitCategory {
    static let all = [
        "Health & Wellness", "Fitness", "Learning", "Mindfulness", "Lifestyle", "Productivity",
        "Personal Growth", "Finance",
    ]

    /// A few for every kind of habit.
    static let icons = [
        "💧", "👟", "🏃", "🧘", "🤸", "🚴", "🏊", "🥦", "🍎", "🌙", "💊", "📖", "📚", "✏️", "🎧", "🎨", "🎹", "🧠", "✅", "🗒️",
        "🧺", "💰", "📞", "👋", "❤️", "🐶", "🪴", "🌱", "☀️", "🙏",
    ]

    static func icon(_ category: String) -> String {
        switch category {
        case "Health & Wellness": "💧"
        case "Fitness": "🏃"
        case "Learning": "📚"
        case "Productivity": "✅"
        case "Personal Growth": "🌱"
        case "Mindfulness": "🧘"
        case "Finance": "💰"
        default: "🏡"
        }
    }
}

/// A habit while it is being made or changed.
struct HabitDraft: Equatable {
    /// What a day's goal is counted in.
    enum Measure: Hashable {
        case once
        case unit(String)
        case custom
    }

    static let units = ["Minutes", "Times", "Pages", "Glasses", "Steps"]

    var name = "" { didSet { name = Self.limited(name, to: 80) } }
    var category = HabitCategory.all[0] { didSet { category = Self.limited(category, to: 40) } }
    /// `nil` for the one that goes with the category.
    var color: HabitTheme?
    /// `nil` for the one that goes with the category.
    var icon: String?
    var note = "" { didSet { note = Self.limited(note, to: 500) } }
    /// `nil` for today.
    var startDate: LocalDay?
    var customUnit = "" { didSet { customUnit = Self.limited(customUnit, to: 24) } }
    /// Empty leaves it to Pip.
    var firstStep = "" { didSet { firstStep = Self.limited(firstStep, to: 60) } }
    var frequency = HabitFrequency.daily
    /// Kept while `isReminding` is off, so that turning it on again restores it.
    var reminderTime = TimeOfDay(hour: 9, minute: 0)
    var isReminding = false
    private(set) var measure = Measure.once
    private(set) var target = 1
    /// The habit being changed.
    let original: Habit?

    init(_ habit: Habit? = nil, firstStep: String? = nil) {
        original = habit
        self.firstStep = firstStep ?? ""
        guard let habit else { return }
        name = habit.name
        category = habit.category
        color = habit.color
        icon = habit.icon == HabitCategory.icon(habit.category) ? nil : habit.icon
        note = habit.details ?? ""
        startDate = habit.startDate
        frequency = habit.frequency
        if let time = habit.reminderTime.flatMap(TimeOfDay.init) {
            reminderTime = time
            isReminding = true
        }
        if case .amount(let target, let unit) = habit.goal {
            self.target = target
            measure = Self.units.contains(unit) ? .unit(unit) : .custom
            if measure == .custom { customUnit = unit }
        }
    }

    // MARK: Goal

    mutating func choose(_ measure: Measure) {
        guard measure != self.measure else { return }
        self.measure = measure
        target = switch measure {
        case .once, .custom: 1
        case .unit("Glasses"): 6
        case .unit("Steps"): 3_000
        case .unit("Times"): 3
        case .unit: 10
        }
    }

    mutating func raiseTarget() {
        if canRaise { target = Self.targets.first { $0 > target } ?? target }
    }

    mutating func lowerTarget() {
        if canLower { target = Self.targets.last { $0 < target } ?? target }
    }

    /// Once is once.
    var canRaise: Bool { measure != .once && target < Self.targets.last! }
    var canLower: Bool { measure != .once && target > 1 }

    /// Fine steps for small goals, large ones for large goals.
    private static let targets: [Int] =
        Array(1...20) + stride(from: 25, through: 60, by: 5) + stride(from: 70, through: 200, by: 10)
        + stride(from: 250, through: 500, by: 50) + stride(from: 600, through: 2_000, by: 100)
        + stride(from: 2_500, through: 20_000, by: 500) + stride(from: 25_000, through: 50_000, by: 5_000)

    private var goal: HabitGoal {
        switch measure {
        case .once: .once
        case .unit(let unit): .amount(target, unit: unit)
        case .custom: .amount(target, unit: customUnit.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    // MARK: First step

    /// What Pip would suggest for the habit as it is now.
    var suggestedFirstStep: String { StartAction.suggestion(name: name, goal: goal).title }

    /// `nil` when it is left to Pip.
    var chosenFirstStep: String? {
        let step = firstStep.trimmingCharacters(in: .whitespacesAndNewlines)
        return step.isEmpty ? nil : step
    }

    // MARK: Days

    /// How often a week, on whichever days. `nil` when it is about the days.
    var timesAWeek: Int? {
        get { if case .weeklyTarget(let times) = frequency { times } else { nil } }
        set { frequency = newValue.map { .weeklyTarget(min(max($0, 1), 7)) } ?? .daily }
    }

    // MARK: Result

    /// `nil` until there is enough to save.
    func habit(today: LocalDay) -> Habit? {
        var habit = original ?? Habit(name: "", category: category, icon: "", startDate: today)
        habit.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        habit.category = category.trimmingCharacters(in: .whitespacesAndNewlines)
        habit.icon = icon ?? HabitCategory.icon(habit.category)
        // Its own colour, so there is nothing to remember.
        habit.color = color == HabitTheme(category: habit.category) ? nil : color
        let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        habit.details = note.isEmpty ? nil : note
        habit.startDate = startDate ?? today
        habit.goal = goal
        habit.frequency = frequency
        habit.reminderTime = isReminding ? reminderTime.description : nil
        return habit.isValid ? habit : nil
    }

    /// Counted the way the database counts.
    private static func limited(_ text: String, to length: Int) -> String {
        var text = text
        while text.unicodeScalars.count > length { text.removeLast() }
        return text
    }
}

extension HabitTheme {
    /// For somebody who can't see the colour.
    var title: String {
        switch self {
        case .water: "Blue"
        case .slate: "Grey"
        case .violet: "Violet"
        case .green: "Green"
        case .peach: "Orange"
        }
    }
}

import Foundation

/// In the user's language.
extension Weekday {
    var name: String { Calendar.current.standaloneWeekdaySymbols[rawValue % 7] }
    var short: String { Calendar.current.shortStandaloneWeekdaySymbols[rawValue % 7] }
    var initial: String { Calendar.current.veryShortStandaloneWeekdaySymbols[rawValue % 7] }

    /// Starting on the day the user's weeks start.
    static var inOrder: [Weekday] {
        // Foundation counts from Sunday = 1, ISO from Monday = 1.
        let first = (Calendar.current.firstWeekday + 5) % 7
        return Array(allCases[first...] + allCases[..<first])
    }
}

extension HabitFrequency {
    /// "Every day", "Weekdays", or "Mon, Wed"
    var summary: String {
        switch self {
        case .daily: "Every day"
        case .weekdays(let days) where days == [.monday, .tuesday, .wednesday, .thursday, .friday]: "Weekdays"
        case .weekdays(let days) where days == [.saturday, .sunday]: "Weekends"
        case .weekdays(let days): Weekday.inOrder.filter(days.contains).map(\.short).joined(separator: ", ")
        case .weeklyTarget(1): "Once a week"
        case .weeklyTarget(let times): "\(times) times a week"
        }
    }
}

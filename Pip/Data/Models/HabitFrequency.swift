import Foundation

enum HabitFrequency: Hashable, Sendable {
    case daily
    case weekdays(Set<Weekday>)
    /// A number of times per week, on whichever days suit.
    case weeklyTarget(Int)

    /// Same rules as `private.is_valid_frequency` in the database.
    var isValid: Bool {
        switch self {
        case .daily: true
        case .weekdays(let days): !days.isEmpty
        case .weeklyTarget(let times): (1...7).contains(times)
        }
    }

    func includes(_ day: LocalDay) -> Bool {
        switch self {
        case .daily, .weeklyTarget: true
        case .weekdays(let days): days.contains(day.weekday)
        }
    }
}

/// The two columns a frequency occupies: `frequency_type` and `frequency_config`.
extension HabitFrequency {
    struct Config: Codable, Equatable, Sendable {
        var weekdays: [Int]?
        var timesPerWeek: Int?

        enum CodingKeys: String, CodingKey {
            case weekdays
            case timesPerWeek = "times_per_week"
        }
    }

    var type: String {
        switch self {
        case .daily: "daily"
        case .weekdays: "weekdays"
        case .weeklyTarget: "weekly_target"
        }
    }

    var config: Config {
        switch self {
        case .daily: Config()
        case .weekdays(let days): Config(weekdays: days.map(\.rawValue).sorted())
        case .weeklyTarget(let times): Config(timesPerWeek: times)
        }
    }

    init?(type: String, config: Config) {
        switch type {
        case "daily":
            self = .daily
        case "weekdays":
            guard let numbers = config.weekdays else { return nil }
            let days = numbers.compactMap(Weekday.init(rawValue:))
            guard days.count == numbers.count else { return nil }
            self = .weekdays(Set(days))
        case "weekly_target":
            guard let times = config.timesPerWeek else { return nil }
            self = .weeklyTarget(times)
        default:
            return nil
        }
        guard isValid else { return nil }
    }
}

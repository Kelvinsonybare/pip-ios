import Foundation

/// A calendar day with no time or time zone, matching Postgres `date`.
///
/// Habits belong to days, not instants: a completion on Tuesday must stay on
/// Tuesday after the user flies somewhere else.
struct LocalDay: Hashable, Sendable {
    let year: Int
    let month: Int
    let day: Int

    /// The day it is at `date` in `timeZone`.
    init(_ date: Date, in timeZone: TimeZone = .current) {
        let parts = Self.calendar(timeZone).dateComponents([.year, .month, .day], from: date)
        year = parts.year!
        month = parts.month!
        day = parts.day!
    }

    /// Parses `yyyy-MM-dd`. Returns `nil` for days that do not exist.
    init?(_ string: String) {
        let parts = string.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.map(\.count) == [4, 2, 2],
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              DateComponents(calendar: Self.utc, year: year, month: month, day: day).isValidDate
        else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// Before there were any habits.
    static let distantPast = LocalDay("2000-01-01")!

    var weekday: Weekday {
        let date = Self.utc.date(from: DateComponents(year: year, month: month, day: day))!
        // Foundation counts from Sunday = 1, ISO from Monday = 1.
        return Weekday(rawValue: (Self.utc.component(.weekday, from: date) + 5) % 7 + 1)!
    }

    /// Noon on this day, for showing it in the user's language.
    var date: Date {
        Self.calendar(.current).date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    func adding(days: Int) -> LocalDay {
        // Out-of-range days roll over into the neighbouring month.
        let date = Self.utc.date(from: DateComponents(year: year, month: month, day: day + days))!
        return LocalDay(date, in: .gmt)
    }

    /// The Monday. ISO weeks everywhere, like the database's.
    var startOfWeek: LocalDay { adding(days: 1 - weekday.rawValue) }

    // Always Gregorian, whatever calendar the device displays.
    private static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
    private static let utc = calendar(.gmt)
}

extension LocalDay: CustomStringConvertible {
    var description: String { String(format: "%04d-%02d-%02d", year, month, day) }
}

extension LocalDay: Comparable {
    static func < (a: LocalDay, b: LocalDay) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }
}

extension LocalDay: Codable {
    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let string = try container.decode(String.self)
        guard let day = LocalDay(string) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a day: \(string)")
        }
        self = day
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

/// ISO weekday numbers, as stored in the database.
enum Weekday: Int, CaseIterable, Codable, Sendable {
    case monday = 1, tuesday, wednesday, thursday, friday, saturday, sunday
}

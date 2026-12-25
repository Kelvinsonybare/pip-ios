import Foundation

/// A calendar month, like `LocalDay` without a time zone.
struct Month: Hashable, Comparable, Sendable {
    let first: LocalDay

    init(_ day: LocalDay) { first = day.adding(days: 1 - day.day) }

    var days: [LocalDay] {
        (0..<31).map { first.adding(days: $0) }.filter { $0.month == first.month }
    }
    var next: Month { Month(first.adding(days: 31)) }
    var previous: Month { Month(first.adding(days: -1)) }

    /// How many days of the month before share the first week.
    var leadingDays: Int { Weekday.inOrder.firstIndex(of: first.weekday) ?? 0 }

    static func < (a: Month, b: Month) -> Bool { a.first < b.first }
}

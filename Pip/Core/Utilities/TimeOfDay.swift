import Foundation

/// A time on the clock, wherever the user is. Written `HH:mm`.
struct TimeOfDay: Hashable, Sendable {
    let hour: Int
    let minute: Int

    init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    init(_ date: Date) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        self.init(hour: parts.hour!, minute: parts.minute!)
    }

    init?(_ string: String) {
        guard string.wholeMatch(of: /([01][0-9]|2[0-3]):[0-5][0-9]/) != nil else { return nil }
        self.init(hour: Int(string.prefix(2))!, minute: Int(string.suffix(2))!)
    }

    /// The way the user's phone writes it, such as "8:30 AM".
    var formatted: String { date.formatted(date: .omitted, time: .shortened) }

    /// On a day without a clock change, so that every time exists.
    var date: Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 15, hour: hour, minute: minute))!
    }
}

extension TimeOfDay: CustomStringConvertible {
    var description: String { String(format: "%02d:%02d", hour, minute) }
}

extension TimeOfDay: Comparable {
    static func < (a: TimeOfDay, b: TimeOfDay) -> Bool { (a.hour, a.minute) < (b.hour, b.minute) }
}

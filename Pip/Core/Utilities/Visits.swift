import Foundation

/// Remembers which day the app was last opened on this device.
@MainActor
final class Visits {
    private static let key = "lastVisit"
    private let defaults: UserDefaults?
    private var last: LocalDay?

    init(defaults: UserDefaults) {
        self.defaults = defaults
        last = defaults.string(forKey: Self.key).flatMap { LocalDay($0) }
    }

    /// Forgets everything afterwards. For tests and previews.
    init(last: LocalDay?) {
        defaults = nil
        self.last = last
    }

    /// - Returns: the day of the visit before this one, if there was one.
    func record(_ today: LocalDay) -> LocalDay? {
        defer {
            last = today
            defaults?.set(today.description, forKey: Self.key)
        }
        return last
    }
}

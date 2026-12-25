import Foundation

/// How somebody wants to go about a day. Decides how much is asked of them; it
/// says nothing about how they are.
enum Energy: String, CaseIterable, Codable, Sendable {
    case ready, slow, overwhelmed
    case lowMotivation = "low_motivation"

    /// How many habits to keep in view. `nil` for all of them.
    var limit: Int? {
        switch self {
        case .ready: nil
        case .slow: 2
        case .overwhelmed, .lowMotivation: 1
        }
    }
}

/// At most one for each day. Stored in `daily_checkins`.
struct CheckIn: Identifiable, Equatable, Sendable {
    let day: LocalDay
    var energy: Energy

    /// Only for this device: the database goes by the user and the day.
    var id: UUID { Self.id(day) }

    static func id(_ day: LocalDay) -> UUID {
        UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)).id(for: day.description)
    }
}

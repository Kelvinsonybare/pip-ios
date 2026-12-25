import Foundation

/// What Pip wears. Each needs some points, which are never spent.
enum Coat: String, CaseIterable, Codable, Sendable {
    case blue, violet, mint, peach

    var points: Int {
        switch self {
        case .blue: 0
        case .violet: 50
        case .mint: 150
        case .peach: 300
        }
    }
}

/// Who somebody is to Pip. Stored in `profiles`.
struct Profile: Identifiable, Equatable, Sendable {
    /// What Pip calls them. Empty until they say.
    var name = ""
    var coat = Coat.blue

    /// There is only one, and only for this device: the database goes by the user.
    var id: UUID { Self.id }
    static let id = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1))

    /// Mirrors the database's check.
    var isValid: Bool { name.unicodeScalars.count <= 80 }
}

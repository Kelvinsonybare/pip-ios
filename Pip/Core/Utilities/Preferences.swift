import Observation
import SwiftUI

/// How somebody likes the app on this device. Not part of their account.
@MainActor
@Observable
final class Preferences {
    enum Appearance: String, CaseIterable, Sendable {
        case automatic, light, dark

        var colorScheme: ColorScheme? {
            switch self {
            case .automatic: nil
            case .light: .light
            case .dark: .dark
            }
        }
    }

    var appearance: Appearance { didSet { defaults?.set(appearance.rawValue, forKey: "appearance") } }
    /// Reduce Motion in the phone's settings goes before this.
    var isAnimated: Bool { didSet { defaults?.set(isAnimated, forKey: "isAnimated") } }
    /// Whether reminders come at all; habits keep their times either way.
    var isReminding: Bool { didSet { defaults?.set(isReminding, forKey: "isReminding") } }

    @ObservationIgnored private let defaults: UserDefaults?

    /// - Parameter defaults: `nil` forgets everything afterwards. For tests and previews.
    init(defaults: UserDefaults?) {
        self.defaults = defaults
        appearance = defaults?.string(forKey: "appearance").flatMap(Appearance.init) ?? .automatic
        isAnimated = defaults?.object(forKey: "isAnimated") as? Bool ?? true
        isReminding = defaults?.object(forKey: "isReminding") as? Bool ?? true
    }
}

extension EnvironmentValues {
    /// Whether to keep still: Reduce Motion is on, or animations are off in Pip.
    @Entry var reduceMotion = false
}

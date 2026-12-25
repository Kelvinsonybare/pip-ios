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
    /// In the evening, what was done that day. Never on a day without anything.
    var isSummingUp: Bool { didSet { defaults?.set(isSummingUp, forKey: "isSummingUp") } }
    /// On Sunday, what the week came to.
    var isCelebrating: Bool { didSet { defaults?.set(isCelebrating, forKey: "isCelebrating") } }
    /// Once, after a few days away.
    var isInviting: Bool { didSet { defaults?.set(isInviting, forKey: "isInviting") } }
    /// Whether to tell the makers of Pip which features are used. Only if asked to.
    var isSharingUsage: Bool { didSet { defaults?.set(isSharingUsage, forKey: "isSharingUsage") } }

    @ObservationIgnored private let defaults: UserDefaults?

    /// - Parameter defaults: `nil` forgets everything afterwards. For tests and previews.
    init(defaults: UserDefaults?) {
        self.defaults = defaults
        func flag(_ key: String, or standard: Bool) -> Bool { defaults?.object(forKey: key) as? Bool ?? standard }
        appearance = defaults?.string(forKey: "appearance").flatMap(Appearance.init) ?? .automatic
        isAnimated = flag("isAnimated", or: true)
        isReminding = flag("isReminding", or: true)
        isSummingUp = flag("isSummingUp", or: false)
        isCelebrating = flag("isCelebrating", or: true)
        isInviting = flag("isInviting", or: true)
        isSharingUsage = flag("isSharingUsage", or: false)
    }
}

extension EnvironmentValues {
    /// Whether to keep still: Reduce Motion is on, or animations are off in Pip.
    @Entry var reduceMotion = false
}

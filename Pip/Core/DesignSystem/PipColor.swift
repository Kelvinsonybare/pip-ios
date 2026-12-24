import SwiftUI
import UIKit

/// A colour with a light and a dark value, kept as raw hex so that contrast can
/// be checked in tests.
struct PipColorToken: Sendable {
    let light: UInt32
    let dark: UInt32

    var color: Color {
        Color(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

/// There is deliberately no "missed" colour: a missed habit is never an error.
enum PipPalette {
    static let background = PipColorToken(light: 0xF4F8FD, dark: 0x0E1624)
    static let surface = PipColorToken(light: 0xFFFFFF, dark: 0x182338)
    static let border = PipColorToken(light: 0x73849E, dark: 0x6F82A3)
    static let textPrimary = PipColorToken(light: 0x15233B, dark: 0xEEF4FB)
    static let textSecondary = PipColorToken(light: 0x4A5B75, dark: 0xA9B9CF)
    static let accent = PipColorToken(light: 0x1F5FBF, dark: 0x8BBBFF)
    static let onAccent = PipColorToken(light: 0xFFFFFF, dark: 0x0B1B33)
    static let success = PipColorToken(light: 0x1E7A4F, dark: 0x6FD3A0)
    /// Destructive actions, such as deleting an account.
    static let destructive = PipColorToken(light: 0xB3372F, dark: 0xFF9C92)
}

enum PipColor {
    static let background = PipPalette.background.color
    static let surface = PipPalette.surface.color
    static let border = PipPalette.border.color
    static let textPrimary = PipPalette.textPrimary.color
    static let textSecondary = PipPalette.textSecondary.color
    static let accent = PipPalette.accent.color
    static let onAccent = PipPalette.onAccent.color
    static let success = PipPalette.success.color
    static let destructive = PipPalette.destructive.color
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

import SwiftUI
import UIKit

/// A colour with a light and a dark value, kept as raw hex so that contrast can
/// be checked in tests.
struct PipColorToken: Hashable, Sendable {
    let light: UInt32
    let dark: UInt32

    var color: Color {
        Color(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

/// White space, one ink, and Pip. Colour otherwise belongs to habits.
///
/// There is deliberately no "missed" colour: a missed habit is never an error.
enum PipPalette {
    static let background = PipColorToken(light: 0xFFFFFF, dark: 0x10141F)
    /// Text and primary controls.
    static let ink = PipColorToken(light: 0x272E45, dark: 0xF0F3FB)
    static let onInk = PipColorToken(light: 0xFFFFFF, dark: 0x171C2B)
    static let inkSoft = PipColorToken(light: 0x5B6278, dark: 0xA3ABC0)
    /// The empty part of a chart, and round buttons.
    static let track = PipColorToken(light: 0xF3F5F9, dark: 0x1C2232)
    /// The bottom of the welcome screen. Pip's coat in shadow, in either mode.
    static let deepCoat = PipColorToken(light: 0x1C2C94, dark: 0x1C2C94)
}

enum PipColor {
    static let background = PipPalette.background.color
    static let ink = PipPalette.ink.color
    static let onInk = PipPalette.onInk.color
    static let inkSoft = PipPalette.inkSoft.color
    static let track = PipPalette.track.color
    static let deepCoat = PipPalette.deepCoat.color
}

/// What a habit looks like: its tint, and the line that draws its progress.
enum HabitTheme: String, CaseIterable, Codable, Sendable {
    case water, slate, violet, green, peach

    init(category: String) {
        self = switch category {
        case "Health & Wellness": .water
        case "Fitness", "Productivity": .slate
        case "Learning", "Personal Growth": .violet
        case "Mindfulness", "Finance": .peach
        default: .green
        }
    }

    var softToken: PipColorToken {
        switch self {
        case .water: PipColorToken(light: 0xDCECF9, dark: 0x1D3450)
        case .slate: PipColorToken(light: 0xEDEFF7, dark: 0x262D42)
        case .violet: PipColorToken(light: 0xEBE4FC, dark: 0x322A52)
        case .green: PipColorToken(light: 0xE0F1E4, dark: 0x1E3A2B)
        case .peach: PipColorToken(light: 0xFCEADD, dark: 0x452F20)
        }
    }

    var strongToken: PipColorToken {
        switch self {
        case .water: PipColorToken(light: 0x3478BE, dark: 0x7DB7F0)
        case .slate: PipColorToken(light: 0x272E45, dark: 0xD5DBEC)
        case .violet: PipColorToken(light: 0x7459CC, dark: 0xB4A0F5)
        case .green: PipColorToken(light: 0x3A8156, dark: 0x86D3A2)
        case .peach: PipColorToken(light: 0xB25D28, dark: 0xF2AC7C)
        }
    }

    /// The bottom of the pool.
    var deepToken: PipColorToken {
        switch self {
        case .water: PipColorToken(light: 0x8DB4EA, dark: 0x2A568F)
        case .slate: PipColorToken(light: 0xA3ACCB, dark: 0x465170)
        case .violet: PipColorToken(light: 0xB3A0EC, dark: 0x54439A)
        case .green: PipColorToken(light: 0x93CBA5, dark: 0x2F6E4A)
        case .peach: PipColorToken(light: 0xF0B48C, dark: 0x8A5230)
        }
    }

    var soft: Color { softToken.color }
    var strong: Color { strongToken.color }
    var deep: Color { deepToken.color }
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

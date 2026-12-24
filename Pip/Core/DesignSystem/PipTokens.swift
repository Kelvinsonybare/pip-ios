import SwiftUI

enum PipSpacing {
    static let xSmall: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 16
    static let large: CGFloat = 24
    static let xLarge: CGFloat = 40
}

enum PipRadius {
    static let control: CGFloat = 14
    static let card: CGFloat = 22
}

enum PipSize {
    /// Apple's minimum comfortable touch target.
    static let minimumTouchTarget: CGFloat = 44
}

/// Built on system text styles, so everything follows Dynamic Type.
enum PipTypography {
    static let display = Font.system(.largeTitle, design: .rounded, weight: .bold)
    static let title = Font.system(.title2, design: .rounded, weight: .bold)
    static let headline = Font.system(.headline, design: .rounded)
    static let body = Font.system(.body, design: .rounded)
    static let caption = Font.system(.caption, design: .rounded)
}

enum PipMotion {
    /// A lively spring, or a plain short fade when the user prefers less motion.
    static func reaction(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.65)
    }
}

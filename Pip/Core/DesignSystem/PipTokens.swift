import SwiftUI

enum PipSpacing {
    static let xSmall: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 16
    /// The margin on both sides of every screen.
    static let page: CGFloat = 24
}

/// Google Sans (SIL Open Font License). Sizes follow Dynamic Type.
enum PipTypography {
    /// The one number a screen is about.
    static let hero = bold(112, .largeTitle)
    static let value = bold(48, .largeTitle)
    static let title = bold(34, .largeTitle)
    static let headline = bold(17, .headline)
    static let button = medium(17, .headline)
    static let body = regular(16, .body)
    static let bubble = medium(15, .subheadline)
    static let caption = regular(13, .caption)
    static let captionButton = medium(13, .caption)
    static let chart = bold(12, .caption)

    private static func regular(_ size: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom("GoogleSans-Regular", size: size, relativeTo: style)
    }
    private static func medium(_ size: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom("GoogleSans-Medium", size: size, relativeTo: style)
    }
    private static func bold(_ size: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom("GoogleSans-Bold", size: size, relativeTo: style)
    }
}

enum PipMotion {
    /// Pip travelling between screens, and the screens around them.
    static func travel(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.62, dampingFraction: 0.78)
    }

    /// Small answers to a tap.
    static func reaction(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.6)
    }
}

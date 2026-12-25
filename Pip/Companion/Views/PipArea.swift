import SwiftUI

/// The room on a page where Pip stands and talks. Tapping it tickles them.
struct PipArea: View {
    let companion: PipCompanion
    let gapChanged: (CGRect) -> Void

    @Environment(\.reduceMotion) private var reduceMotion

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button { companion.tickle() } label: {
            Color.clear.contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            PipBubble(text: companion.line)
                .frame(maxWidth: typeSize.isAccessibilitySize ? 190 : 150, alignment: .trailing)
                .padding(.trailing, PipSpacing.page)
                .padding(.top, 14)
                .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: companion.line)
                .allowsHitTesting(false)
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("root")) } action: { gapChanged($0) }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Pip says: \(companion.line)")
        .accessibilityAction { companion.tickle() }
    }
}

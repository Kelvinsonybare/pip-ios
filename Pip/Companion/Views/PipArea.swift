import SwiftUI

/// The room on a page where Pip stands and talks. Tapping it gets an answer.
struct PipArea: View {
    let companion: PipCompanion
    let gapChanged: (CGRect) -> Void
    /// Instead of what Pip usually does when tapped.
    var tap: (() -> Void)?

    @Environment(\.reduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: answer) {
            Color.clear.contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            Group {
                if !companion.line.isEmpty { PipBubble(text: companion.line) }
            }
            .frame(maxWidth: typeSize.isAccessibilitySize ? 170 : 150, alignment: .trailing)
            .padding(.trailing, PipSpacing.page)
            .padding(.top, 14)
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: companion.line)
            .allowsHitTesting(false)
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("root")) } action: { gapChanged($0) }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Pip says: \(companion.line)")
        .accessibilityAction(.default, answer)
    }

    private func answer() { if let tap { tap() } else { companion.tap() } }
}

import SwiftUI

/// A heading, room for Pip, and a panel that Pip peeks over. The panel is opaque
/// so that it hides Pip's lower half. Scrolls only when the text needs it to.
struct PageLayout<Header: View, Gap: View, Panel: View>: View {
    @ViewBuilder let header: Header
    @ViewBuilder let gap: Gap
    @ViewBuilder let panel: Panel

    var body: some View {
        GeometryReader { screen in
            ScrollView {
                VStack(spacing: 0) {
                    header
                        .padding(.horizontal, PipSpacing.page)
                        .padding(.top, PipSpacing.small)
                    gap
                        .frame(minHeight: 190, maxHeight: .infinity)
                    VStack(spacing: 0) { panel }
                        .padding(.horizontal, PipSpacing.page)
                        .padding(.top, PipSpacing.medium)
                        .padding(.bottom, PipSpacing.small)
                        .background {
                            // Reaches past the screen, in case the page is pulled up.
                            PipColor.background.padding(.bottom, -600)
                        }
                }
                .frame(minHeight: screen.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
    }
}

/// Gives way slightly under the finger.
struct PressableButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .opacity(configuration.isPressed && reduceMotion ? 0.7 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
}

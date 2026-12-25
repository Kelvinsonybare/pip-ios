import SwiftUI

/// A heading, room for Pip, and a panel that Pip peeks over. The panel is opaque
/// so that it hides Pip's lower half. Scrolls only when the text needs it to.
struct PageLayout<Header: View, Gap: View, Panel: View>: View {
    /// How small Pip may get before the page scrolls instead.
    var minGap: CGFloat = 190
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
                        .frame(minHeight: minGap, maxHeight: .infinity)
                    VStack(spacing: 0) { panel }
                        // Only Pip gives way. Rows with a least height would
                        // otherwise shrink to it, and run into each other.
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, PipSpacing.page)
                        .padding(.top, PipSpacing.medium)
                        .padding(.bottom, PipSpacing.small)
                        .background {
                            // Reaches past the screen, in case the page is pulled up.
                            PipColor.background.padding(.bottom, -600)
                        }
                }
                .frame(minHeight: screen.size.height)
                .overlay(alignment: .top) { statusBarBackground(screen) }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
    }

    /// Keeps the text from running through the clock once the page is scrolled.
    private func statusBarBackground(_ screen: GeometryProxy) -> some View {
        let height = screen.safeAreaInsets.top
        let start = screen.frame(in: .global).minY
        return PipColor.background
            .frame(height: height)
            .visualEffect { view, place in
                let scrolled = start - place.frame(in: .global).minY
                return view
                    .offset(y: scrolled - height)
                    .opacity(scrolled > 1 ? 1 : 0)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Gives way slightly under the finger.
struct PressableButtonStyle: ButtonStyle {
    @Environment(\.reduceMotion) private var reduceMotion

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

/// The full-width button. One prominent one per screen.
struct CapsuleButton: View {
    let title: LocalizedStringKey
    var isProminent = true
    var isWorking = false
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(PipTypography.button)
                .multilineTextAlignment(.center)
                .wholeText()
                .opacity(isWorking ? 0 : 1)
                .overlay { if isWorking { ProgressView().tint(foreground) } }
                .foregroundStyle(foreground)
                .padding(.horizontal, PipSpacing.medium)
                .frame(maxWidth: .infinity, minHeight: 58)
                .background(isProminent ? PipColor.ink : PipColor.track, in: Capsule())
                .opacity(isEnabled || isWorking ? 1 : 0.35)
        }
        .buttonStyle(.pressable)
        .allowsHitTesting(!isWorking)
    }

    private var foreground: Color { isProminent ? PipColor.onInk : PipColor.ink }
}

struct RoundButton: View {
    let symbol: String
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(PipColor.ink)
                .frame(width: 46, height: 46)
                .background(PipColor.track, in: Circle())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(label)
    }
}

/// The title at the top of a page, and the line below it.
struct PageHeading: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(PipTypography.title)
                .foregroundStyle(PipColor.ink)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(PipTypography.body)
                .foregroundStyle(PipColor.inkSoft)
        }
        .wholeText()
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// Text takes the lines it needs, rather than ending in "…" where the page
    /// is short of room. Pip makes room, or the page scrolls.
    func wholeText() -> some View {
        fixedSize(horizontal: false, vertical: true)
    }
}

/// For the way out: as wide as the buttons above it, but without a shape.
struct QuietButton: View {
    let title: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(PipTypography.button)
                .foregroundStyle(PipColor.inkSoft)
                .multilineTextAlignment(.center)
                .wholeText()
                .frame(maxWidth: .infinity, minHeight: 46)
                .contentShape(.rect)
        }
        .buttonStyle(.pressable)
    }
}

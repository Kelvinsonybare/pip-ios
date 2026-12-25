import SwiftUI

/// Pip fills the screen and the words sit in the shadow of their coat.
struct WelcomeView: View {
    let companion: PipCompanion
    let start: () -> Void
    /// `nil` when there are no accounts.
    let signIn: (() -> Void)?

    @Environment(\.reduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: PipSpacing.small) {
            pip
            Text("Small steps.\nBetter days.")
                .font(PipTypography.title)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text("A little Pip along the way.")
                .font(PipTypography.body)
                .padding(.bottom, PipSpacing.page)
            Button(action: start) {
                Text("Get started")
                    .font(PipTypography.button)
                    .foregroundStyle(PipPalette.deepCoat.color)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background(.white, in: Capsule())
            }
            .buttonStyle(.pressable)
            if let signIn {
                Button(action: signIn) {
                    Text("I already have a Pip")
                        .font(PipTypography.button)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .contentShape(.rect)
                }
                .buttonStyle(.pressable)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, PipSpacing.page)
        .padding(.bottom, signIn == nil ? PipSpacing.medium : PipSpacing.xSmall)
        .frame(maxWidth: .infinity)
        .background {
            LinearGradient(
                stops: [
                    .init(color: PipColor.deepCoat.opacity(0), location: 0.55),
                    .init(color: PipColor.deepCoat.opacity(0.75), location: 0.65),
                    .init(color: PipColor.deepCoat, location: 0.71),
                ],
                startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
        }
    }

    /// Tapping Pip gets to know them a little.
    private var pip: some View {
        Button(action: companion.introduce) { Color.clear.contentShape(.rect) }
            .buttonStyle(.plain)
            .overlay(alignment: .topTrailing) {
                if !companion.line.isEmpty {
                    PipBubble(text: companion.line)
                        .padding(.top, PipSpacing.small)
                        .transition(.scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: companion.line)
            .accessibilityLabel(companion.line.isEmpty ? "Meet Pip" : "Pip says: \(companion.line)")
    }
}

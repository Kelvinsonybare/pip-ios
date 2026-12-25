import SwiftUI

/// Asks how much today should hold. Never needed, and never asked twice.
struct CheckInView: View {
    let current: Energy?
    /// Where Pip can stand.
    let gapChanged: (CGRect) -> Void
    let close: () -> Void
    let choose: (Energy) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        PageLayout {
            PageHeading(title: "How's today?", detail: "Pip can make it lighter.")
        } gap: {
            Color.clear.onGeometryChange(for: CGRect.self) { $0.frame(in: .named("root")) } action: { gapChanged($0) }
        } panel: {
            let columns = Array(
                repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2)
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(Energy.allCases, id: \.self) { tile($0) }
            }
            QuietButton(title: "Skip", action: close)
                .padding(.top, PipSpacing.small)
        }
    }

    private func tile(_ energy: Energy) -> some View {
        let isChosen = energy == current
        return Button { choose(energy) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(energy.title)
                    .font(PipTypography.headline)
                    .foregroundStyle(PipColor.ink)
                    // The longest one just misses its tile. Larger text wraps instead.
                    .lineLimit(typeSize <= .large ? 1 : nil)
                    .minimumScaleFactor(typeSize <= .large ? 0.8 : 1)
                Text(energy.plan)
                    .font(PipTypography.caption)
                    .foregroundStyle(PipColor.inkSoft)
                    .wholeText()
                Spacer(minLength: 14)
                Squiggle(theme: energy.theme, progress: 1)
                    .frame(height: 24)
            }
            .multilineTextAlignment(.leading)
            .padding(PipSpacing.medium)
            .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
            .background(energy.theme.soft, in: .rect(cornerRadius: 26, style: .continuous))
            .overlay {
                if isChosen {
                    RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(PipColor.ink, lineWidth: 2)
                }
            }
            .contentShape(.rect(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

extension Energy {
    var title: String {
        switch self {
        case .ready: "Ready to go"
        case .slow: "Taking it slowly"
        case .overwhelmed: "Feeling overwhelmed"
        case .lowMotivation: "Not very motivated"
        }
    }

    /// What choosing it does.
    var plan: String {
        switch self {
        case .ready: "Everything on the list"
        case .slow: "Two things today"
        case .overwhelmed: "Just one thing"
        case .lowMotivation: "One tiny step"
        }
    }

    var theme: HabitTheme {
        switch self {
        case .ready: .green
        case .slow: .water
        case .overwhelmed: .peach
        case .lowMotivation: .violet
        }
    }
}

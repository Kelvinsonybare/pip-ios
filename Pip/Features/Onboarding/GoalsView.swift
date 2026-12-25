import SwiftUI

/// Asks what somebody would like more of, so that the suggestions suit them.
struct GoalsView: View {
    let companion: PipCompanion
    let gapChanged: (CGRect) -> Void
    @Binding var aims: Set<Aim>
    let done: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        PageLayout {
            PageHeading(title: "What would you\nlike more of?", detail: "Pick any. Pip has ideas for each.")
        } gap: {
            PipArea(companion: companion, gapChanged: gapChanged, tap: companion.introduce)
        } panel: {
            let columns = Array(
                repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2)
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(Aim.allCases, id: \.self) { tile($0) }
            }
            .animation(.easeInOut(duration: 0.35), value: aims)
            .sensoryFeedback(.selection, trigger: aims)

            CapsuleButton(title: "Next", action: done)
                .disabled(aims.isEmpty)
                .padding(.top, PipSpacing.page)
            QuietButton(title: "Skip") {
                aims = []
                done()
            }
            .padding(.top, PipSpacing.xSmall)
        }
    }

    private func tile(_ aim: Aim) -> some View {
        let isChosen = aims.contains(aim)
        return Button { aims.formSymmetricDifference([aim]) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(aim.title)
                    .font(PipTypography.headline)
                    .foregroundStyle(PipColor.ink)
                    .multilineTextAlignment(.leading)
                    .wholeText()
                Spacer(minLength: 12)
                Squiggle(theme: aim.theme, progress: isChosen ? 1 : 0)
                    .frame(height: 20)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
            .background(isChosen ? aim.theme.soft : PipColor.track, in: .rect(cornerRadius: 26, style: .continuous))
            .contentShape(.rect(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

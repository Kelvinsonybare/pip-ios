import SwiftUI

/// A row of choices of which one is chosen. Runs off the edge of the screen when
/// there are many.
struct ChipRow<Value: Hashable>: View {
    let choices: [Value]
    let selection: Value
    let title: (Value) -> String
    let theme: (Value) -> HabitTheme
    let choose: (Value) -> Void

    var body: some View {
        ScrollViewReader { row in
            ScrollView(.horizontal) {
                HStack(spacing: PipSpacing.small) {
                    ForEach(choices, id: \.self) { choice in
                        chip(choice)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .onAppear { row.scrollTo(selection, anchor: .center) }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func chip(_ choice: Value) -> some View {
        let isChosen = choice == selection
        return Button { choose(choice) } label: {
            Text(title(choice))
                .font(PipTypography.bubble)
                .foregroundStyle(isChosen ? PipColor.background : PipColor.ink)
                .padding(.horizontal, PipSpacing.medium)
                .frame(minHeight: 44)
                .background(isChosen ? theme(choice).strong : PipColor.track, in: Capsule())
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

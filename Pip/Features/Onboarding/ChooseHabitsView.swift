import SwiftUI

struct ChooseHabitsView: View {
    let suggestions: [HabitSuggestion]
    let companion: PipCompanion
    let gapChanged: (CGRect) -> Void
    @Binding var chosen: [HabitSuggestion]
    let makeOwn: () -> Void
    let done: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isShowingAll = false

    /// The rest is a tap away, so that Pip still fits on the page.
    private var shown: [HabitSuggestion] {
        isShowingAll ? suggestions : suggestions.enumerated().filter { $0.offset < 6 || chosen.contains($0.element) }.map(\.element)
    }

    var body: some View {
        PageLayout {
            PageHeading(title: "What shall we\nlook after?", detail: "Pick one or two. Small is good.")
        } gap: {
            PipArea(companion: companion, gapChanged: gapChanged, tap: companion.introduce)
        } panel: {
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 3), spacing: 12) {
                ForEach(shown) { suggestion in
                    let isChosen = chosen.contains(suggestion)
                    Button {
                        if isChosen {
                            chosen.removeAll { $0 == suggestion }
                        } else {
                            chosen.append(suggestion)
                        }
                    } label: {
                        HabitTile(
                            name: suggestion.name, goal: suggestion.goal,
                            theme: HabitTheme(category: suggestion.category),
                            progress: isChosen ? 1 : 0, isTinted: isChosen)
                    }
                    .buttonStyle(.pressable)
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                }
            }
            .animation(.easeInOut(duration: 0.35), value: chosen)
            .sensoryFeedback(.selection, trigger: chosen)

            CapsuleButton(title: "Let's go", action: done)
                .disabled(chosen.isEmpty)
                .padding(.top, PipSpacing.page)
            HStack {
                if !isShowingAll { QuietButton(title: "More ideas") { isShowingAll = true } }
                QuietButton(title: "Make your own", action: makeOwn)
            }
            .padding(.top, PipSpacing.xSmall)
        }
    }
}

import SwiftUI

struct ChooseHabitsView: View {
    /// Where Pip can stand.
    let gapChanged: (CGRect) -> Void
    @Binding var chosen: [HabitSuggestion]
    let makeOwn: () -> Void
    let done: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        PageLayout {
            PageHeading(title: "What shall we\nlook after?", detail: "Pick one or two. Small is good.")
        } gap: {
            Color.clear.onGeometryChange(for: CGRect.self) { $0.frame(in: .named("root")) } action: { gapChanged($0) }
        } panel: {
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 3), spacing: 12) {
                ForEach(HabitSuggestion.all) { suggestion in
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
            QuietButton(title: "Make your own", action: makeOwn)
                .padding(.top, PipSpacing.xSmall)
        }
    }
}

import SwiftUI

struct ChooseHabitsView: View {
    /// Where Pip can stand.
    let gapChanged: (CGRect) -> Void
    let done: ([HabitSuggestion]) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var chosen: [HabitSuggestion] = []

    var body: some View {
        PageLayout {
            VStack(alignment: .leading, spacing: 6) {
                Text("What shall we\nlook after?")
                    .font(PipTypography.title)
                    .foregroundStyle(PipColor.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("Pick one or two. Small is good.")
                    .font(PipTypography.body)
                    .foregroundStyle(PipColor.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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

            Button { done(chosen) } label: {
                Text("Let's go")
                    .font(PipTypography.button)
                    .foregroundStyle(PipColor.onInk)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background(PipColor.ink, in: Capsule())
                    .opacity(chosen.isEmpty ? 0.35 : 1)
            }
            .buttonStyle(.pressable)
            .disabled(chosen.isEmpty)
            .padding(.top, PipSpacing.page)
        }
    }
}

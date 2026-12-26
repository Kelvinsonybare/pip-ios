import SwiftUI

/// Every habit, whether or not it is for today.
struct HabitsView: View {
    let habits: [Habit]
    /// Where Pip can stand.
    let gapChanged: (CGRect) -> Void
    let close: () -> Void
    let open: (Habit) -> Void
    let add: () -> Void

    var body: some View {
        PageLayout {
            HStack(alignment: .top) {
                PageHeading(title: "Your habits", detail: "Tap one to change it.")
                RoundButton(symbol: "xmark", label: "Close", action: close)
            }
        } gap: {
            Color.clear.onGeometryChange(for: CGRect.self) { $0.frame(in: .named("root")) } action: { gapChanged($0) }
        } panel: {
            VStack(spacing: PipSpacing.xSmall) {
                ForEach(habits.filter(\.isActive) + habits.filter { !$0.isActive }) { habit in
                    Button { open(habit) } label: { HabitRowLabel(habit: habit) }
                        .buttonStyle(.pressable)
                }
            }
            CapsuleButton(title: "New habit", action: add)
                .padding(.top, PipSpacing.page)
        }
    }
}

private struct HabitRowLabel: View {
    let habit: Habit
    @ScaledMetric(relativeTo: .caption) private var iconSize: CGFloat = 13

    var body: some View {
        let theme = habit.theme
        HStack(spacing: 14) {
            Squiggle(theme: theme, progress: habit.isActive ? 1 : 0)
                .frame(width: 44, height: 18)
                .padding(.horizontal, 10)
                .padding(.vertical, 15)
                .background(habit.isActive ? theme.soft : PipColor.track, in: .rect(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(habit.name)
                        .font(PipTypography.headline)
                        .foregroundStyle(habit.isActive ? PipColor.ink : PipColor.inkSoft)
                    icon
                }
                Text(detail)
                    .font(PipTypography.caption)
                    .foregroundStyle(PipColor.inkSoft)
            }
            .multilineTextAlignment(.leading)
            .wholeText()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 6)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    /// Drawn, as it is a picture beside the name rather than something to read.
    private var icon: some View {
        Canvas { context, size in
            context.draw(
                Text(habit.icon).font(.system(size: iconSize)),
                at: CGPoint(x: size.width / 2, y: size.height / 2))
        }
        .frame(width: iconSize * 1.4, height: iconSize * 1.4)
        // Emoji reach a little below the line that they stand on.
        .alignmentGuide(.firstTextBaseline) { $0.height * 0.78 }
        .accessibilityHidden(true)
    }

    private var detail: String {
        let plan = [habit.goal.summary, habit.frequency.summary]
        let time = habit.reminderTime.flatMap(TimeOfDay.init)?.formatted
        return (habit.isActive ? plan + [time].compactMap { $0 } : ["Paused"]).joined(separator: " · ")
    }
}

import SwiftUI

/// Seven round buttons, one for each day.
struct WeekdayPicker: View {
    @Binding var frequency: HabitFrequency
    let theme: HabitTheme

    var body: some View {
        HStack(spacing: PipSpacing.xSmall) {
            ForEach(Weekday.inOrder, id: \.self) { day in
                let isChosen = frequency.days.contains(day)
                Button { frequency.toggle(day) } label: {
                    Text(day.initial)
                        .font(PipTypography.bubble)
                        .foregroundStyle(isChosen ? PipColor.background : PipColor.inkSoft)
                        .frame(maxWidth: 46, minHeight: 46)
                        .background(isChosen ? theme.strong : PipColor.track, in: Circle())
                        .frame(maxWidth: .infinity)
                        .contentShape(.rect)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(day.name)
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .sensoryFeedback(.selection, trigger: frequency)
    }
}

extension HabitFrequency {
    var days: Set<Weekday> {
        if case .weekdays(let days) = self { days } else { Set(Weekday.allCases) }
    }

    /// The last day stays: to have none, pause the habit.
    mutating func toggle(_ day: Weekday) {
        let new = days.symmetricDifference([day])
        guard !new.isEmpty else { return }
        self = new.count == Weekday.allCases.count ? .daily : .weekdays(new)
    }
}

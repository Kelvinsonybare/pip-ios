import SwiftUI

/// When the first habits happen, and whether Pip may bring them up. Every day and
/// no reminder is fine, too.
struct ScheduleView: View {
    let companion: PipCompanion
    let gapChanged: (CGRect) -> Void
    let back: () -> Void
    let done: (HabitFrequency, TimeOfDay?) -> Void

    @Environment(\.reduceMotion) private var reduceMotion
    @State private var frequency = HabitFrequency.daily
    @State private var reminder: TimeOfDay?

    private static let times: [TimeOfDay?] = [
        nil, TimeOfDay(hour: 8, minute: 30), TimeOfDay(hour: 13, minute: 30), TimeOfDay(hour: 20, minute: 30),
    ]

    var body: some View {
        PageLayout {
            HStack(alignment: .top) {
                PageHeading(title: "When suits you?", detail: "You can change this any time.")
                RoundButton(symbol: "chevron.left", label: "Back", action: back)
            }
        } gap: {
            PipArea(companion: companion, gapChanged: gapChanged, tap: companion.introduce)
        } panel: {
            VStack(alignment: .leading, spacing: PipSpacing.medium) {
                heading("On these days")
                WeekdayPicker(frequency: $frequency, theme: .water)
                heading("A nudge from Pip?")
                ChipRow(choices: Self.times, selection: reminder, title: title, theme: { _ in .water }) { reminder = $0 }
                Text(reminder.map { "One friendly note at \($0.formatted). Your iPhone asks first." } ?? "No reminders. Pip waits right here.")
                    .font(PipTypography.caption)
                    .foregroundStyle(PipColor.inkSoft)
                    .wholeText()
            }
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: reminder)
            CapsuleButton(title: "Looks good") { done(frequency, reminder) }
                .padding(.top, PipSpacing.page)
            QuietButton(title: "Skip") { done(.daily, nil) }
                .padding(.top, PipSpacing.xSmall)
        }
    }

    private func heading(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(PipTypography.button)
            .foregroundStyle(PipColor.ink)
            .wholeText()
            .accessibilityAddTraits(.isHeader)
    }

    private func title(_ time: TimeOfDay?) -> String {
        switch time?.hour {
        case nil: "No, thanks"
        case 8: "Morning"
        case 13: "Afternoon"
        default: "Evening"
        }
    }
}

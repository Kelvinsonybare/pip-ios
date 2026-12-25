import SwiftUI

/// Looking back: what was done, on a calendar whose days fill up like the bars at
/// home. Nothing marks a day on which nothing was done.
struct HistoryView: View {
    let history: History
    let companion: PipCompanion
    let gapChanged: (CGRect) -> Void
    let close: () -> Void
    let openMe: () -> Void

    @Environment(\.reduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var habitID: UUID?
    @State private var month: Month
    @State private var day: LocalDay

    init(
        history: History, companion: PipCompanion, gapChanged: @escaping (CGRect) -> Void, close: @escaping () -> Void,
        openMe: @escaping () -> Void
    ) {
        self.history = history
        self.companion = companion
        self.gapChanged = gapChanged
        self.close = close
        self.openMe = openMe
        _month = State(initialValue: Month(history.today))
        _day = State(initialValue: history.today)
    }

    /// `nil` for all of them together.
    private var habit: Habit? { history.habits.first { $0.id == habitID } }
    private var theme: HabitTheme { habit?.theme ?? .water }

    var body: some View {
        PageLayout(minGap: 130) {
            HStack(alignment: .top) {
                PageHeading(title: "Your progress", detail: "It all counts, and it all stays.")
                RoundButton(symbol: "xmark", label: "Close", action: close)
            }
        } gap: {
            PipArea(companion: companion, gapChanged: gapChanged)
        } panel: {
            VStack(alignment: .leading, spacing: PipSpacing.medium) {
                if history.habits.count > 1 { habits }
                numbers
                insights
                VStack(spacing: PipSpacing.xSmall) {
                    monthHeading
                    calendar
                }
                if Month(day) == month { dayDetail } else { invitation }
                together
            }
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: habitID)
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: month)
        }
        .onChange(of: habitID, initial: true) { companion.lookBack(history.trend(of: habit)) }
    }

    private var habits: some View {
        ChipRow(
            choices: [nil] + history.habits.map { Optional($0.id) }, selection: habitID,
            title: { id in history.habits.first { $0.id == id }?.name ?? "Everything" },
            theme: { id in history.habits.first { $0.id == id }?.theme ?? .water }
        ) { habitID = $0 }
    }

    // MARK: Numbers

    private var numbers: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: PipSpacing.small))
            : AnyLayout(HStackLayout(alignment: .top, spacing: PipSpacing.page))
        let name = month.first.date.formatted(.dateTime.month(.wide))
        return layout {
            number(history.doneCount(history.week, of: habit), "done in 7 days")
            number(history.doneCount(month.days, of: habit), "done in \(name)")
            number(history.startCount(month.days, of: habit), "times started")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func number(_ value: Int, _ caption: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value.formatted())
                .font(PipTypography.title)
                .foregroundStyle(PipColor.ink)
                .contentTransition(.numericText(value: Double(value)))
            Text(caption)
                .font(PipTypography.caption)
                .foregroundStyle(PipColor.inkSoft)
        }
        .wholeText()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var insights: some View {
        let insights = history.insights(of: habit)
        if !insights.isEmpty {
            VStack(alignment: .leading, spacing: PipSpacing.xSmall) {
                ForEach(insights, id: \.self) { insight in
                    Text(insight.text)
                        .font(PipTypography.bubble)
                        .foregroundStyle(PipColor.ink)
                        .wholeText()
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.soft, in: .rect(cornerRadius: 22, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("insights")
        }
    }

    /// The way to points and badges.
    private var together: some View {
        Button(action: openMe) {
            HStack {
                Text("Points and badges")
                    .font(PipTypography.button)
                    .foregroundStyle(PipColor.ink)
                    .wholeText()
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(PipColor.inkSoft)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 46)
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .accessibilityIdentifier("me")
    }

    // MARK: Calendar

    private var monthHeading: some View {
        HStack(spacing: PipSpacing.small) {
            Text(month.first.date, format: .dateTime.month(.wide).year())
                .font(PipTypography.headline)
                .foregroundStyle(PipColor.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("month")
            turn("chevron.left", "Previous month", to: month.previous, isPossible: month > history.firstMonth)
            turn("chevron.right", "Next month", to: month.next, isPossible: month < Month(history.today))
        }
    }

    private func turn(_ symbol: String, _ label: LocalizedStringKey, to new: Month, isPossible: Bool) -> some View {
        Button { month = new } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(PipColor.ink)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .disabled(!isPossible)
        .opacity(isPossible ? 1 : 0.25)
        .accessibilityLabel(label)
    }

    private var calendar: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
            ForEach(Weekday.inOrder, id: \.self) { weekday in
                Text(weekday.initial)
                    .font(PipTypography.caption)
                    .foregroundStyle(PipColor.inkSoft)
                    .padding(.bottom, PipSpacing.xSmall)
                    .accessibilityHidden(true)
            }
            ForEach(0..<month.leadingDays, id: \.self) { _ in
                Color.clear.accessibilityHidden(true)
            }
            ForEach(month.days, id: \.self) { cell($0) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .sensoryFeedback(.selection, trigger: day)
    }

    private func cell(_ date: LocalDay) -> some View {
        let isFuture = date > history.today
        let share = isFuture ? 0 : history.share(on: date, of: habit)
        let isFull = share >= 1
        let height: CGFloat = 38
        return Button { day = date } label: {
            ZStack(alignment: .bottom) {
                PipColor.track.opacity(isFuture ? 0 : 1)
                (isFull ? theme.strong : theme.soft)
                    // Enough to see, however little it was.
                    .frame(height: share > 0 ? max(height * share, 10) : 0)
                Text(date.day.formatted())
                    .font(PipTypography.chart)
                    .foregroundStyle(isFull ? PipColor.background : share > 0 ? PipColor.ink : PipColor.inkSoft)
                    .frame(maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipShape(.rect(cornerRadius: 12, style: .continuous))
            .overlay {
                if date == day {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(PipColor.ink, lineWidth: 2)
                        .padding(-2)
                }
            }
            .padding(3)
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .disabled(isFuture)
        .accessibilityLabel(date.date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityValue(isFull ? "All done" : share > 0 ? "\(Int(share * 100)) percent" : "")
        .accessibilityAddTraits(date == day ? .isSelected : [])
        .accessibilityHidden(isFuture)
    }

    /// What happened on the chosen day, in words.
    private var dayDetail: some View {
        let title = day == history.today
            ? String(localized: "Today") : day.date.formatted(.dateTime.weekday(.wide).day().month(.wide))
        let done = (habit.map { [$0] } ?? history.habits).compactMap { habit -> String? in
            let value = history.value(habit, on: day)
            if value > 0 { return habit.goal == .once ? habit.name : "\(habit.name) \(value.formatted())/\(habit.goal.target.formatted())" }
            return history.hasStarted(habit, on: day) ? "\(habit.name) started" : nil
        }
        return note(title, done.isEmpty ? String(localized: "A quiet day") : done.joined(separator: " · "))
            .accessibilityIdentifier("day")
    }

    /// While the chosen day is in another month.
    private var invitation: some View {
        note(String(localized: "Look closer"), String(localized: "Tap a day to see what you did."))
    }

    private func note(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(PipTypography.headline)
                .foregroundStyle(PipColor.ink)
            Text(detail)
                .font(PipTypography.caption)
                .foregroundStyle(PipColor.inkSoft)
                .wholeText()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

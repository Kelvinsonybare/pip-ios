import SwiftUI

struct HomeView: View {
    let model: DayModel
    let companion: PipCompanion
    /// Where Pip can stand.
    let gapChanged: (CGRect) -> Void
    let open: () -> Void
    let start: () -> Void
    let checkIn: () -> Void
    let openProgress: () -> Void
    let openSettings: () -> Void
    let openHabits: () -> Void
    let addHabit: () -> Void

    @Environment(\.reduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        PageLayout {
            header
        } gap: {
            PipArea(companion: companion, gapChanged: gapChanged)
        } panel: {
            if let habit = model.focus {
                focus(habit)
                if !model.isDone(habit) {
                    startSmall(habit)
                        .padding(.top, 12)
                        .transition(.opacity)
                }
                chartHeading
                WeekChart(week: model.week(of: habit), goal: habit.goal, theme: habit.theme, open: open)
                tilesHeading
                tiles
            } else {
                dayOff
            }
        }
        .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: model.focusID)
        .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: model.focus.map(model.isDone))
        .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: model.isLighter)
        .onAppear(perform: greet)
        .onChange(of: model.focusID) { greet() }
    }

    private func greet() {
        guard let habit = model.focus else { return companion.enjoyDayOff() }
        companion.look(at: habit, isDone: model.isDone(habit))
    }

    /// The day is never broken in two: where the words are too big for one row, it
    /// has a row of its own.
    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    dayTitle.fixedSize()
                    // The line below can wrap, so it has no say in which one fits.
                    belowDay.frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
                }
                count.padding(.leading, PipSpacing.small)
                settingsButton
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    count
                    Spacer()
                    settingsButton
                }
                dayTitle
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    // Still what VoiceOver reads first.
                    .accessibilitySortPriority(1)
                belowDay
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
        }
    }

    private var dayTitle: some View {
        Text(shownDay, format: .dateTime.weekday(.wide))
            .font(PipTypography.title)
            .foregroundStyle(PipColor.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private var shownDay: Date {
        #if DEBUG
        // The longest name there is, for the walkthroughs with larger text.
        if CommandLine.arguments.contains("-pip-wednesday") { return Date(timeIntervalSince1970: 6.5 * 86_400) }
        #endif
        return .now
    }

    @ViewBuilder private var belowDay: some View {
        if model.habits.isEmpty {
            Text(PipDialogue.motto)
                .font(PipTypography.body)
                .foregroundStyle(PipColor.inkSoft)
        } else {
            today
        }
    }

    @ViewBuilder private var count: some View {
        if !model.habits.isEmpty {
            Text("\(model.doneCount)/\(model.kept.count)")
                .font(PipTypography.title)
                .foregroundStyle(PipColor.ink)
                .contentTransition(.numericText())
                .animation(.snappy, value: model.doneCount)
                .accessibilityLabel("\(model.doneCount) of \(model.kept.count) habits done today")
        }
    }

    private var settingsButton: some View {
        RoundButton(symbol: "gearshape.fill", label: "Settings", action: openSettings)
            .padding(.leading, PipSpacing.small)
    }

    /// Asks how today is, and then says what they made of it.
    private var today: some View {
        Button(action: checkIn) {
            HStack(spacing: 6) {
                Text(model.energy?.title ?? "How's today?")
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .font(PipTypography.body)
            .foregroundStyle(PipColor.inkSoft)
            .padding(.vertical, 12)
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        // Easy to hit without taking up more room than the words.
        .padding(.vertical, -12)
        .accessibilityIdentifier("today")
    }

    private func focus(_ habit: Habit) -> some View {
        let isOnce = habit.goal == .once
        let isDone = model.isDone(habit)
        // Something that is only done or not is ticked off, and can be unticked.
        let isTicked = isOnce && isDone
        return HStack(alignment: .center) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(habit.name)
                        .font(PipTypography.body)
                        .foregroundStyle(PipColor.inkSoft)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(isOnce ? (isDone ? "Done" : "To do") : model.value(habit).formatted())
                            .font(PipTypography.value)
                            .foregroundStyle(PipColor.ink)
                            .contentTransition(.numericText())
                            .animation(.snappy, value: model.value(habit))
                        if !isOnce {
                            Text("of \(habit.goal.summary)")
                                .font(PipTypography.body)
                                .foregroundStyle(PipColor.inkSoft)
                        }
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens \(habit.name)")
            .accessibilityIdentifier("focus")
            Spacer()
            Button {
                if isTicked { model.removeStep(from: habit) } else { model.addStep(to: habit) }
            } label: {
                let theme = habit.theme
                Image(systemName: isOnce ? "checkmark" : "plus")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(isTicked ? theme.strong : PipColor.onInk)
                    .frame(width: 58, height: 58)
                    .background(isTicked ? theme.soft : PipColor.ink, in: Circle())
            }
            .buttonStyle(.pressable)
            .sensoryFeedback(.impact(flexibility: .soft), trigger: model.value(habit))
            .accessibilityLabel(
                isTicked ? "Mark as not done" : isOnce ? "Mark as done" : "Add \(habit.goal.step.formatted())")
            .accessibilityIdentifier("add")
        }
    }

    /// The smallest way into the habit.
    private func startSmall(_ habit: Habit) -> some View {
        let theme = habit.theme
        let step = model.firstStep(of: habit).title
        return Button(action: start) {
            HStack(spacing: PipSpacing.small) {
                Text(step)
                    .font(PipTypography.bubble)
                    .foregroundStyle(PipColor.ink)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.right")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.strong)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(minHeight: 48)
            .background(theme.soft, in: .rect(cornerRadius: 24, style: .continuous))
            .contentShape(.rect(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("Start small: \(step)")
        .accessibilityIdentifier("start")
    }

    private var dayOff: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Nothing planned")
                .font(PipTypography.title)
                .foregroundStyle(PipColor.ink)
            Text("Your habits come back on their own days.")
                .font(PipTypography.body)
                .foregroundStyle(PipColor.inkSoft)
            CapsuleButton(title: "All habits", isProminent: false, action: openHabits)
                .padding(.top, PipSpacing.medium)
            QuietButton(title: "New habit", action: addHabit)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var chartHeading: some View {
        HStack {
            Text("Last 7 days")
                .font(PipTypography.caption)
                .foregroundStyle(PipColor.inkSoft)
                .accessibilityHidden(true)
            Spacer()
            textButton("Progress", action: openProgress)
        }
        .padding(.top, 6)
    }

    private var tilesHeading: some View {
        HStack {
            if model.isLighter || !model.others.isEmpty {
                Text(model.isLighter ? "The rest can wait" : "Also today")
                    .font(PipTypography.caption)
                    .foregroundStyle(PipColor.inkSoft)
            }
            Spacer()
            if model.isLighter {
                textButton("Show all") { model.showAll() }
            } else {
                textButton("All habits", action: openHabits)
            }
        }
        .padding(.top, PipSpacing.xSmall)
    }

    private func textButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(PipTypography.captionButton)
                .foregroundStyle(PipColor.ink)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.pressable)
    }

    /// Today's other habits, and room for a new one.
    @ViewBuilder private var tiles: some View {
        let others = model.others
        if typeSize.isAccessibilitySize {
            VStack(spacing: 12) {
                ForEach(others) { tile($0) }
                if !model.isLighter { newTile }
            }
        } else if others.count >= 3 || typeSize > .large {
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    Group {
                        ForEach(others) { tile($0) }
                        if !model.isLighter { newTile }
                    }
                    .containerRelativeFrame(.horizontal, count: 7, span: typeSize > .large ? 3 : 2, spacing: 12)
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        } else if !(model.isLighter && others.isEmpty) {
            HStack(spacing: 12) {
                ForEach(others) { tile($0) }
                if !model.isLighter { newTile }
                // Always a third of the width each.
                ForEach(others.count..<(model.isLighter ? 3 : 2), id: \.self) { _ in
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                }
            }
        }
    }

    private func tile(_ habit: Habit) -> some View {
        Button { model.select(habit.id) } label: {
            HabitTile(
                name: habit.name, goal: habit.goal, theme: habit.theme,
                progress: model.progress(habit))
        }
        .buttonStyle(.pressable)
        .accessibilityValue(habit.goal.progress(model.value(habit)))
        .accessibilityHint("Shows it above")
    }

    private var newTile: some View {
        Button(action: addHabit) {
            VStack(alignment: .leading, spacing: 0) {
                Text("New")
                    .font(PipTypography.headline)
                Spacer(minLength: 14)
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(height: 24)
            }
            .foregroundStyle(PipColor.ink)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 116, alignment: .leading)
            .background(PipColor.track, in: .rect(cornerRadius: 26, style: .continuous))
            .contentShape(.rect(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("New habit")
    }
}

private struct WeekChart: View {
    let week: [DayValue]
    let goal: HabitGoal
    let theme: HabitTheme
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                ForEach(week) { item in
                    bar(item.day, item.value, isToday: item.day == week.last?.day)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Last 7 days")
        .accessibilityValue(week.filter { $0.value > 0 }
            .map { "\($0.day.weekday.name): \(goal.progress($0.value))" }
            .joined(separator: ", "))
        .accessibilityAction(.default, open)
        .accessibilityIdentifier("week")
    }

    private func bar(_ day: LocalDay, _ value: Int, isToday: Bool) -> some View {
        let height: CGFloat = 78
        let share = min(Double(value) / Double(goal.target), 1)
        return VStack(spacing: 8) {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(PipColor.track)
                if value > 0 {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isToday ? PipColor.ink : theme.soft)
                        .overlay(alignment: .top) {
                            Group {
                                if goal == .once {
                                    Image(systemName: "checkmark")
                                } else {
                                    Text(value.formatted(.number.notation(.compactName)))
                                }
                            }
                                .font(PipTypography.chart)
                                .foregroundStyle(isToday ? PipColor.onInk : PipColor.ink)
                                .minimumScaleFactor(0.6)
                                .lineLimit(1)
                                .padding(.top, 6)
                                .padding(.horizontal, 2)
                        }
                        // Tall enough for its number, however small the value.
                        .frame(height: 28 + (height - 28) * share)
                }
            }
            .frame(height: height)
            .animation(.spring(response: 0.45, dampingFraction: 0.7), value: value)
            Text(day.weekday.initial)
                .font(isToday ? PipTypography.chart : PipTypography.caption)
                .foregroundStyle(isToday ? PipColor.ink : PipColor.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

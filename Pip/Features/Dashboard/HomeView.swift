import SwiftUI

struct HomeView: View {
    let model: DayModel
    let companion: PipCompanion
    /// Where Pip can stand.
    let gapChanged: (CGRect) -> Void
    let open: () -> Void
    /// `nil` when there are no accounts.
    let openAccount: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        PageLayout {
            header
        } gap: {
            pipArea
        } panel: {
            if let habit = model.focus {
                focus(habit)
                WeekChart(week: model.week(of: habit), goal: habit.goal, theme: HabitTheme(category: habit.category), open: open)
                    .padding(.top, 18)
                tiles
                    .padding(.top, 22)
            }
        }
        .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: model.focusID)
        .onAppear(perform: greet)
        .onChange(of: model.focusID) { greet() }
    }

    private func greet() {
        guard let habit = model.focus else { return }
        companion.look(at: habit, isDone: model.isDone(habit))
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Date.now, format: .dateTime.weekday(.wide))
                    .font(PipTypography.title)
                    .foregroundStyle(PipColor.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("A little is still a lot")
                    .font(PipTypography.body)
                    .foregroundStyle(PipColor.inkSoft)
            }
            Spacer()
            Text("\(model.doneCount)/\(model.habits.count)")
                .font(PipTypography.title)
                .foregroundStyle(PipColor.ink)
                .contentTransition(.numericText())
                .animation(.snappy, value: model.doneCount)
                .accessibilityLabel("\(model.doneCount) of \(model.habits.count) habits done today")
            if let openAccount {
                RoundButton(symbol: "person.fill", label: "Your account", action: openAccount)
                    .padding(.leading, PipSpacing.small)
            }
        }
    }

    private var pipArea: some View {
        Button { companion.tickle() } label: {
            Color.clear.contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            PipBubble(text: companion.line)
                .frame(maxWidth: 150, alignment: .trailing)
                .padding(.trailing, PipSpacing.page)
                .padding(.top, 14)
                .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: companion.line)
                .allowsHitTesting(false)
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("root")) } action: { gapChanged($0) }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Pip says: \(companion.line)")
        .accessibilityAction { companion.tickle() }
    }

    private func focus(_ habit: Habit) -> some View {
        HStack(alignment: .center) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(habit.name)
                        .font(PipTypography.body)
                        .foregroundStyle(PipColor.inkSoft)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(model.value(habit).formatted())
                            .font(PipTypography.value)
                            .foregroundStyle(PipColor.ink)
                            .contentTransition(.numericText())
                            .animation(.snappy, value: model.value(habit))
                        Text("of \(habit.goal.summary)")
                            .font(PipTypography.body)
                            .foregroundStyle(PipColor.inkSoft)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens \(habit.name)")
            .accessibilityIdentifier("focus")
            Spacer()
            Button { model.addStep(to: habit) } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(PipColor.onInk)
                    .frame(width: 58, height: 58)
                    .background(PipColor.ink, in: Circle())
            }
            .buttonStyle(.pressable)
            .sensoryFeedback(.impact(flexibility: .soft), trigger: model.value(habit))
            .accessibilityLabel("Add \(habit.goal.step.formatted())")
            .accessibilityIdentifier("add")
        }
    }

    @ViewBuilder private var tiles: some View {
        let others = model.others
        if typeSize.isAccessibilitySize {
            VStack(spacing: 12) {
                ForEach(others) { tile($0) }
            }
        } else if others.count > 3 {
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(others) { tile($0).containerRelativeFrame(.horizontal, count: 7, span: 2, spacing: 12) }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        } else {
            HStack(spacing: 12) {
                ForEach(others) { tile($0) }
            }
        }
    }

    private func tile(_ habit: Habit) -> some View {
        Button { model.select(habit) } label: {
            HabitTile(
                name: habit.name, goal: habit.goal, theme: HabitTheme(category: habit.category),
                progress: model.progress(habit))
        }
        .buttonStyle(.pressable)
        .accessibilityValue("\(model.value(habit).formatted()) done")
        .accessibilityHint("Shows it above")
    }
}

private struct WeekChart: View {
    let week: [DayValue]
    let goal: HabitGoal
    let theme: HabitTheme
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Last 7 days")
                    .font(PipTypography.caption)
                    .foregroundStyle(PipColor.inkSoft)
                HStack(spacing: 10) {
                    ForEach(week) { item in
                        bar(item.day, item.value, isToday: item.day == week.last?.day)
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Last 7 days")
        .accessibilityValue(week.filter { $0.value > 0 }
            .map { "\($0.day.weekday.name): \($0.value.formatted())" }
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
                            Text(value.formatted(.number.notation(.compactName)))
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

private extension Weekday {
    /// In the user's language.
    var name: String { Calendar.current.standaloneWeekdaySymbols[rawValue % 7] }
    var initial: String { Calendar.current.veryShortStandaloneWeekdaySymbols[rawValue % 7] }
}

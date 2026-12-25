import SwiftUI

/// Makes a habit, or changes one.
struct HabitEditorView: View {
    let today: LocalDay
    /// The ones that somebody made up for other habits.
    let ownCategories: [String]
    /// Whether the user turned notifications off for Pip.
    let remindersAreOff: Bool
    /// Where Pip can stand.
    let gapChanged: (CGRect) -> Void
    let close: () -> Void
    /// With the first step they chose, if they did.
    let save: (Habit, String?) -> Void
    let delete: (Habit) -> Void

    @Environment(\.reduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var draft: HabitDraft
    @State private var isDeleting = false
    /// The category is being typed.
    @State private var isNamingCategory = false
    @State private var isShowingMore = false
    @FocusState private var isTyping: Bool

    init(
        habit: Habit?, firstStep: String?, today: LocalDay, ownCategories: [String], remindersAreOff: Bool,
        gapChanged: @escaping (CGRect) -> Void,
        close: @escaping () -> Void, save: @escaping (Habit, String?) -> Void, delete: @escaping (Habit) -> Void
    ) {
        self.today = today
        self.ownCategories = ownCategories
        self.remindersAreOff = remindersAreOff
        self.gapChanged = gapChanged
        self.close = close
        self.save = save
        self.delete = delete
        _draft = State(initialValue: HabitDraft(habit, firstStep: firstStep))
    }

    private var theme: HabitTheme { draft.color ?? HabitTheme(category: draft.category) }

    var body: some View {
        PageLayout(minGap: 130) {
            HStack(alignment: .top) {
                if draft.original == nil {
                    PageHeading(title: "New habit", detail: "Small is good.")
                } else {
                    PageHeading(title: "Change habit", detail: "Your history stays.")
                }
                RoundButton(symbol: "xmark", label: "Close", action: close)
            }
        } gap: {
            Color.clear.onGeometryChange(for: CGRect.self) { $0.frame(in: .named("root")) } action: { gapChanged($0) }
        } panel: {
            VStack(spacing: PipSpacing.medium) {
                name
                VStack(spacing: PipSpacing.small) {
                    categories
                    if isNamingCategory { categoryName }
                }
                VStack(spacing: PipSpacing.small) {
                    amount
                    measures
                }
                firstStep
                VStack(spacing: PipSpacing.small) {
                    rhythm
                    if draft.timesAWeek == nil {
                        WeekdayPicker(frequency: $draft.frequency, theme: theme)
                    } else {
                        times
                    }
                }
                reminder
                more
                VStack(spacing: PipSpacing.xSmall) {
                    buttons
                }
            }
            // Not for typing.
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: draft.category)
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: draft.measure)
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: draft.target)
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: draft.frequency)
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: draft.color)
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: isNamingCategory)
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: isShowingMore)
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: draft.isReminding)
        }
        .scrollDismissesKeyboard(.interactively)
        .alert("Delete \(draft.original?.name ?? "")?", isPresented: $isDeleting, presenting: draft.original) { habit in
            Button("Delete", role: .destructive) { delete(habit) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Its history will be gone too. Pause it to keep that.")
        }
    }

    // MARK: What

    private var name: some View {
        TextField("Name", text: $draft.name, prompt: Text("Name").foregroundStyle(PipColor.inkSoft))
            .font(PipTypography.button)
            .foregroundStyle(PipColor.ink)
            .multilineTextAlignment(.center)
            .submitLabel(.done)
            .focused($isTyping)
            .padding(.horizontal, PipSpacing.page)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(theme.soft, in: Capsule())
            .contentShape(.capsule)
            .onTapGesture { isTyping = true }
    }

    private var categories: some View {
        let known = HabitCategory.all + ownCategories
        // Another version of the app may know other ones.
        let choices = known.contains(draft.category) || isNamingCategory ? known : [draft.category] + known
        // The last one makes room for a new one.
        return ChipRow(
            choices: choices.map(Optional.some) + [nil], selection: isNamingCategory ? nil : draft.category,
            title: { $0 ?? String(localized: "Your own") }, theme: { $0.map(HabitTheme.init(category:)) ?? theme }
        ) { category in
            isNamingCategory = category == nil
            draft.category = category ?? ""
        }
    }

    private var categoryName: some View {
        TextField("Category", text: $draft.category, prompt: Text("What is it part of?").foregroundStyle(PipColor.inkSoft))
            .font(PipTypography.body)
            .foregroundStyle(PipColor.ink)
            .multilineTextAlignment(.center)
            .submitLabel(.done)
            .frame(minHeight: 46)
            .accessibilityLabel("Category")
    }

    // MARK: How much

    private var amount: some View {
        HStack(spacing: PipSpacing.small) {
            RoundButton(symbol: "minus", label: "Less") { draft.lowerTarget() }
                .disabled(!draft.canLower)
                .opacity(draft.canLower ? 1 : 0.35)
            Group {
                if draft.measure == .once {
                    Text("Once")
                        .font(PipTypography.title)
                        .foregroundStyle(PipColor.ink)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: PipSpacing.small) {
                        Text(draft.target.formatted())
                            .font(PipTypography.title)
                            .foregroundStyle(PipColor.ink)
                            .contentTransition(.numericText(value: Double(draft.target)))
                            .accessibilityIdentifier("target")
                        unit
                    }
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, minHeight: 46)
            RoundButton(symbol: "plus", label: "More") { draft.raiseTarget() }
                .disabled(!draft.canRaise)
                .opacity(draft.canRaise ? 1 : 0.35)
        }
        .buttonRepeatBehavior(.enabled)
        .sensoryFeedback(.selection, trigger: draft.target)
    }

    @ViewBuilder private var unit: some View {
        switch draft.measure {
        case .once: EmptyView()
        case .unit(let unit):
            Text(unit)
                .font(PipTypography.body)
                .foregroundStyle(PipColor.inkSoft)
        case .custom:
            TextField("Unit", text: $draft.customUnit, prompt: Text("of what?").foregroundStyle(PipColor.inkSoft))
                .font(PipTypography.body)
                .foregroundStyle(PipColor.ink)
                .submitLabel(.done)
                .fixedSize()
                .accessibilityLabel("Unit")
        }
    }

    private var measures: some View {
        ChipRow(
            choices: [.once] + HabitDraft.units.map(HabitDraft.Measure.unit) + [.custom], selection: draft.measure,
            title: { measure in
                switch measure {
                case .once: "Once"
                case .unit(let unit): unit
                case .custom: "Something else"
                }
            },
            theme: { _ in theme }
        ) { draft.choose($0) }
    }

    private var firstStep: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: PipSpacing.medium))
        return layout {
            Text("First step")
                .font(PipTypography.button)
                .foregroundStyle(PipColor.ink)
                .accessibilityHidden(true)
            TextField(
                "First step", text: $draft.firstStep,
                prompt: Text(draft.suggestedFirstStep).foregroundStyle(PipColor.inkSoft)
            )
            .font(PipTypography.body)
            .foregroundStyle(PipColor.ink)
            .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
            // The title is only used for this while there is no prompt.
            .accessibilityLabel("First step")
            .submitLabel(.done)
            .frame(minHeight: 46)
        }
    }

    // MARK: When

    private var rhythm: some View {
        ChipRow(
            choices: [false, true], selection: draft.timesAWeek != nil,
            title: { $0 ? String(localized: "Times a week") : String(localized: "On these days") }, theme: { _ in theme }
        ) { isLoose in
            guard isLoose != (draft.timesAWeek != nil) else { return }
            draft.timesAWeek = isLoose ? 3 : nil
        }
    }

    /// On whichever days suit.
    private var times: some View {
        let times = draft.timesAWeek ?? 1
        return HStack(spacing: PipSpacing.small) {
            RoundButton(symbol: "minus", label: "Fewer times") { draft.timesAWeek = times - 1 }
                .disabled(times <= 1)
                .opacity(times <= 1 ? 0.35 : 1)
            Text(HabitFrequency.weeklyTarget(times).summary)
                .font(PipTypography.button)
                .foregroundStyle(PipColor.ink)
                .multilineTextAlignment(.center)
                .wholeText()
                .frame(maxWidth: .infinity, minHeight: 46)
                .accessibilityIdentifier("times")
            RoundButton(symbol: "plus", label: "More times") { draft.timesAWeek = times + 1 }
                .disabled(times >= 7)
                .opacity(times >= 7 ? 0.35 : 1)
        }
        .sensoryFeedback(.selection, trigger: times)
    }

    private var reminder: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: PipSpacing.small) {
                Text("Remind me")
                    .font(PipTypography.button)
                    .foregroundStyle(PipColor.ink)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                if draft.isReminding && !typeSize.isAccessibilitySize { timePicker }
                Toggle("Remind me", isOn: $draft.isReminding)
                    .labelsHidden()
                    .tint(theme.strong)
            }
            .frame(minHeight: 46)
            if draft.isReminding && typeSize.isAccessibilitySize { timePicker }
            if draft.isReminding && remindersAreOff { NotificationsOffHint() }
        }
    }

    private var timePicker: some View {
        let time = Binding { draft.reminderTime.date } set: { draft.reminderTime = TimeOfDay($0) }
        return DatePicker("Time", selection: time, displayedComponents: .hourAndMinute)
            .labelsHidden()
    }

    // MARK: More

    /// Nobody needs any of this.
    @ViewBuilder private var more: some View {
        if isShowingMore {
            VStack(alignment: .leading, spacing: PipSpacing.medium) {
                icons
                colours
                TextField(
                    "Note", text: $draft.note, prompt: Text("A note to yourself").foregroundStyle(PipColor.inkSoft),
                    axis: .vertical
                )
                .font(PipTypography.body)
                .foregroundStyle(PipColor.ink)
                .accessibilityLabel("Note")
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .frame(minHeight: 46)
                .background(PipColor.track, in: .rect(cornerRadius: 23, style: .continuous))
                starts
            }
        } else {
            QuietButton(title: "More choices") { isShowingMore = true }
        }
    }

    private var icons: some View {
        let own = HabitCategory.icon(draft.category)
        let choices = HabitCategory.icons.filter { $0 != own && $0 != draft.icon }
        return ChipRow(
            choices: [own] + (draft.icon.map { $0 == own ? [] : [$0] } ?? []) + choices, selection: draft.icon ?? own,
            title: { $0 }, theme: { _ in theme }
        ) { draft.icon = $0 == own ? nil : $0 }
    }

    private var colours: some View {
        HStack(spacing: 0) {
            ForEach(HabitTheme.allCases, id: \.self) { choice in
                let isChosen = choice == theme
                Button { draft.color = choice } label: {
                    Squiggle(theme: choice, progress: 1)
                        .frame(width: 30, height: 14)
                        .padding(11)
                        .frame(minHeight: 46)
                        .background(choice.soft, in: .rect(cornerRadius: 16, style: .continuous))
                        .overlay {
                            if isChosen {
                                RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(PipColor.ink, lineWidth: 2)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(.rect)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(choice.title)
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: theme)
    }

    private var starts: some View {
        let first = min(draft.original?.startDate ?? today, today)
        let date = Binding { (draft.startDate ?? today).date } set: { draft.startDate = LocalDay($0) }
        return DatePicker(
            selection: date, in: first.date...today.adding(days: 365).date, displayedComponents: .date
        ) {
            Text("Starts")
                .font(PipTypography.button)
                .foregroundStyle(PipColor.ink)
        }
        .tint(theme.strong)
        .frame(minHeight: 46)
    }

    // MARK: Done

    @ViewBuilder private var buttons: some View {
        let habit = draft.habit(today: today)
        CapsuleButton(title: draft.original == nil ? "Add habit" : "Save") {
            if let habit { save(habit, draft.chosenFirstStep) }
        }
        .disabled(habit == nil)
        if let original = draft.original {
            HStack {
                QuietButton(title: original.isActive ? "Pause" : "Resume") {
                    guard var habit else { return }
                    habit.isActive.toggle()
                    save(habit, draft.chosenFirstStep)
                }
                .disabled(habit == nil)
                QuietButton(title: "Delete") { isDeleting = true }
            }
        }
    }
}

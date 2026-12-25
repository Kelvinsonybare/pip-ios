import SwiftUI

/// Makes a habit, or changes one.
struct HabitEditorView: View {
    let today: LocalDay
    /// Whether the user turned notifications off for Pip.
    let remindersAreOff: Bool
    /// Where Pip can stand.
    let gapChanged: (CGRect) -> Void
    let close: () -> Void
    /// With the first step they chose, if they did.
    let save: (Habit, String?) -> Void
    let delete: (Habit) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openURL) private var openURL
    @State private var draft: HabitDraft
    @State private var isDeleting = false
    @FocusState private var isTyping: Bool

    init(
        habit: Habit?, firstStep: String?, today: LocalDay, remindersAreOff: Bool, gapChanged: @escaping (CGRect) -> Void,
        close: @escaping () -> Void, save: @escaping (Habit, String?) -> Void, delete: @escaping (Habit) -> Void
    ) {
        self.today = today
        self.remindersAreOff = remindersAreOff
        self.gapChanged = gapChanged
        self.close = close
        self.save = save
        self.delete = delete
        _draft = State(initialValue: HabitDraft(habit, firstStep: firstStep))
    }

    private var theme: HabitTheme { HabitTheme(category: draft.category) }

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
                categories
                VStack(spacing: PipSpacing.small) {
                    amount
                    measures
                }
                firstStep
                days
                reminder
                VStack(spacing: PipSpacing.xSmall) {
                    buttons
                }
            }
            // Not for typing.
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: draft.category)
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: draft.measure)
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: draft.target)
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: draft.days)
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
        // Another version of the app may know other ones.
        let choices = HabitCategory.all.contains(draft.category)
            ? HabitCategory.all : [draft.category] + HabitCategory.all
        return ChipRow(
            choices: choices, selection: draft.category, title: { $0 }, theme: HabitTheme.init(category:)
        ) { draft.category = $0 }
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

    private var days: some View {
        HStack(spacing: PipSpacing.xSmall) {
            ForEach(Weekday.inOrder, id: \.self) { day in
                let isChosen = draft.days.contains(day)
                Button { draft.toggle(day) } label: {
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
        .sensoryFeedback(.selection, trigger: draft.days)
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
            if draft.isReminding && remindersAreOff {
                Button {
                    if let settings = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(settings) }
                } label: {
                    Text("Notifications are off for Pip. \(Text("Turn on").underline())")
                        .font(PipTypography.caption)
                        .foregroundStyle(PipColor.inkSoft)
                        .multilineTextAlignment(.leading)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.pressable)
            }
        }
    }

    private var timePicker: some View {
        let time = Binding { draft.reminderTime.date } set: { draft.reminderTime = TimeOfDay($0) }
        return DatePicker("Time", selection: time, displayedComponents: .hourAndMinute)
            .labelsHidden()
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

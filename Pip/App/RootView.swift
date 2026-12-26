import SwiftUI

/// The whole app is one scene with Pip in it. Screens change around them; Pip
/// is never replaced, only moved.
struct RootView: View {
    enum Stage {
        case welcome, goals, choose, schedule, signIn, comeback, home, checkIn, progress, start, pool, settings
        case me, notifications, account, habits, edit
    }

    @State private var model: DayModel
    @State private var companion: PipCompanion
    @State private var stage: Stage
    @State private var gap = CGRect.zero
    /// The screen that `gap` was last measured on.
    @State private var gapStage: Stage?
    /// From "Get started" to the first habit.
    @State private var isOnboarding = false
    @State private var aims: Set<Aim> = []
    @State private var chosen: [HabitSuggestion] = []
    /// The habit that is being started.
    @State private var starting: Habit?
    /// The habit in the editor; `nil` for a new one.
    @State private var editing: Habit?
    /// Where the editor was opened, and where it goes back to.
    @State private var editorOrigin = Stage.home
    /// Where "You and Pip" was opened, and where it goes back to.
    @State private var meOrigin = Stage.settings
    /// What the progress screen shows.
    @State private var history: History?
    /// The visit before this one.
    @State private var lastVisit: LocalDay?
    /// Made when the settings open.
    @State private var export: HabitExport?
    /// When Pip last said hello.
    @State private var greeted: Date?
    private let visits: Visits
    private let preferences: Preferences
    private let reminders: Reminders
    private let accounts: AccountModel?
    private let events: AppEventBus
    private let usage: Usage

    @Environment(\.accessibilityReduceMotion) private var phoneReducesMotion
    @Environment(\.scenePhase) private var scenePhase

    init(dependencies: AppDependencies) {
        let model = DayModel(repository: dependencies.habits)
        accounts = dependencies.accounts
        reminders = dependencies.reminders
        events = dependencies.events
        let usage = dependencies.usage
        self.usage = usage
        visits = dependencies.visits
        preferences = dependencies.preferences
        _model = State(initialValue: model)
        let companion = PipCompanion(events: dependencies.events, around: .init(
            habit: { id in model.habits.first { $0.id == id } }, firstStep: { model.firstStep(of: $0) },
            isDayDone: { model.isDayDone && model.kept.count > 1 }))
        companion.tapped = { usage.note(.pipInteractionTriggered) }
        _companion = State(initialValue: companion)
        _stage = State(initialValue: model.all.isEmpty ? .welcome : .home)
    }

    private var reduceMotion: Bool { phoneReducesMotion || !preferences.isAnimated }

    var body: some View {
        GeometryReader { safe in
            let size = CGSize(
                width: safe.size.width,
                height: safe.size.height + safe.safeAreaInsets.top + safe.safeAreaInsets.bottom)
            ZStack {
                PipColor.background
                pip(size)
                screen(size, safe.safeAreaInsets)
                Cheer(trigger: companion.cheers)
            }
            .frame(width: size.width, height: size.height)
            .coordinateSpace(.named("root"))
            .ignoresSafeArea()
        }
        .environment(\.reduceMotion, reduceMotion)
        .preferredColorScheme(preferences.appearance.colorScheme)
        .alert("That didn't save", isPresented: $model.saveFailed) {
            Button("OK") {}
        } message: {
            Text("Your earlier progress is safe. Please try again.")
        }
        .onChange(of: scenePhase, initial: true) {
            guard scenePhase == .active else {
                if scenePhase == .background { Task { await usage.send() } }
                return
            }
            model.refresh()
            settle()
            welcomeBack()
            reminders.refresh()
            accounts?.resume()
        }
        .onChange(of: model.focus == nil) {
            // Paused, deleted, or midnight has passed.
            if (stage == .pool || stage == .comeback) && model.focus == nil { go(.home) }
        }
        // Another device added something, or midnight has passed.
        .onChange(of: model.changes) { if stage == .progress { history = model.history() } }
        // Pip rests once everything is done.
        .onChange(of: model.isDayDone) { settle() }
        .onChange(of: companion.cheers) { AccessibilityNotification.Announcement(companion.line).post() }
        .sensoryFeedback(.success, trigger: companion.cheers)
        .onChange(of: [preferences.isReminding, preferences.isSummingUp, preferences.isCelebrating, preferences.isInviting]) {
            reminders.refresh()
        }
        .onChange(of: preferences.isSharingUsage) { if !preferences.isSharingUsage { usage.stop() } }
        .onChange(of: reminders.opened, initial: true) { showReminded() }
        .task {
            for await event in events.events() where event == .habitsSynced { showSynced() }
        }
    }

    // MARK: Screens

    @ViewBuilder private func screen(_ size: CGSize, _ insets: EdgeInsets) -> some View {
        Group {
            switch stage {
            case .welcome:
                WelcomeView(
                    companion: companion,
                    start: {
                        isOnboarding = true
                        usage.note(.onboardingStarted)
                        go(.goals)
                        if companion.line.isEmpty { companion.sayHello() }
                    },
                    signIn: accounts.map { _ in { go(.signIn) } })
            case .goals:
                GoalsView(companion: companion, gapChanged: move(to:), aims: $aims) { go(.choose) }
            case .choose:
                ChooseHabitsView(
                    suggestions: HabitSuggestion.suiting(aims), companion: companion, gapChanged: move(to:),
                    chosen: $chosen, makeOwn: { edit(nil) }
                ) { go(.schedule) }
            case .schedule:
                ScheduleView(companion: companion, gapChanged: move(to:), back: { go(.choose) }) { frequency, reminder in
                    addChosen(frequency, reminder)
                    if !model.all.isEmpty { afterChoosing() }
                }
            case .signIn:
                if let accounts {
                    SignInView(
                        accounts: accounts, isReturning: model.all.isEmpty, gapChanged: move(to:),
                        close: { if model.all.isEmpty { go(.welcome) } else { begin() } }
                    ) {
                        model.load()
                        if model.all.isEmpty { go(.choose) } else { begin() }
                    }
                }
            case .home:
                HomeView(
                    model: model, companion: companion, gapChanged: move(to:), open: { go(.pool) },
                    start: { start(model.focus) }, checkIn: { go(.checkIn) }, openProgress: openProgress,
                    openSettings: openSettings,
                    openHabits: { go(.habits) }, addHabit: { edit(nil) })
            case .comeback:
                if let habit = model.easiestHabit {
                    ComebackView(
                        step: model.firstStep(of: habit), habit: habit, companion: companion, gapChanged: move(to:),
                        start: {
                            usage.note(.comebackActionSelected)
                            model.select(habit.id)
                            start(habit)
                        },
                        changePlan: {
                            usage.note(.comebackActionSelected)
                            go(.habits)
                        },
                        close: { go(.home) })
                }
            case .checkIn:
                CheckInView(
                    current: model.energy, gapChanged: move(to:), close: { go(.home) }, choose: plan)
            case .progress:
                if let history {
                    HistoryView(
                        history: history, companion: companion, gapChanged: move(to:), close: { go(.home) }, openMe: openMe)
                }
            case .start:
                if let starting {
                    StartView(
                        habit: starting, model: model, companion: companion, gapChanged: move(to:),
                        close: { go(.home) }
                    ) {
                        // Midnight may have passed meanwhile.
                        go(model.focusID == starting.id ? .pool : .home)
                    }
                }
            case .pool:
                if let habit = model.focus {
                    PoolView(
                        habit: habit, model: model, size: size, close: { go(.home) }, edit: { edit(habit) },
                        timed: companion.keepTime
                    ) { pip(size) }
                }
            case .habits:
                HabitsView(
                    habits: model.all, gapChanged: move(to:), close: { go(.home) }, open: { edit($0) }, add: { edit(nil) })
            case .edit:
                HabitEditorView(
                    habit: editing, firstStep: editing.flatMap(model.chosenFirstStep), today: model.today,
                    ownCategories: model.ownCategories, remindersAreOff: reminders.isDenied, gapChanged: move(to:),
                    close: { go(editorOrigin) }, save: save, delete: delete)
            case .settings:
                SettingsView(
                    preferences: preferences, remindersAreOff: reminders.isDenied, canShareUsage: usage.isPossible,
                    account: accounts?.phase, export: export,
                    gapChanged: move(to:), close: { go(model.all.isEmpty ? .choose : .home) },
                    openMe: openMe, openNotifications: { go(.notifications) },
                    openAccount: { go(accounts?.phase == .guest ? .signIn : .account) })
            case .me:
                MeView(
                    profile: model.profile, points: model.points, badges: model.badges, companion: companion,
                    gapChanged: move(to:), close: { go(meOrigin) }, save: model.save(_:))
            case .notifications:
                NotificationsView(
                    preferences: preferences, isOff: reminders.isDenied, gapChanged: move(to:), close: openSettings)
            case .account:
                if let accounts {
                    AccountView(
                        accounts: accounts, gapChanged: move(to:), close: openSettings, signIn: { go(.signIn) }
                    ) {
                        model.load()
                        reminders.refresh()
                        go(.welcome)
                    }
                }
            }
        }
        .safeAreaPadding(insets)
        .transition(.opacity)
    }

    private func go(_ next: Stage) {
        withAnimation(PipMotion.travel(reduceMotion: reduceMotion)) { stage = next }
        settle()
    }

    /// How Pip holds themselves on this screen.
    private func settle() {
        let posture: PipMood = switch stage {
        case .welcome: .greeting
        case .goals, .choose, .schedule, .signIn, .settings, .notifications, .edit: .curious
        case .checkIn: .thinking
        case .start: .encouraging
        case .home: model.isDayDone || model.habits.isEmpty ? .resting : .idle
        default: .idle
        }
        companion.settle(into: posture, mayNap: stage == .home)
    }

    // MARK: Starting out

    private func afterChoosing() {
        if accounts?.phase == .guest { go(.signIn) } else { begin() }
    }

    /// Straight into the first habit for somebody new, and home for everybody else.
    private func begin() {
        guard isOnboarding else { return go(.home) }
        isOnboarding = false
        usage.note(.onboardingCompleted)
        if let habit = model.focus, !model.isDone(habit) { start(habit) } else { go(.home) }
    }

    // MARK: Today

    private func start(_ habit: Habit?) {
        starting = habit
        go(.start)
    }

    private func openMe() {
        meOrigin = stage == .progress ? .progress : .settings
        companion.lookAtUs()
        go(.me)
    }

    private func openProgress() {
        usage.note(.progressScreenViewed)
        history = model.history()
        go(.progress)
    }

    private func openSettings() {
        export = model.export()
        go(.settings)
    }

    private func plan(_ energy: Energy) {
        guard model.checkIn(energy) else { return }
        companion.agree(energy, about: model.focus)
        if energy == .lowMotivation, let habit = model.focus, !model.isDone(habit) {
            start(habit)
        } else {
            go(.home)
        }
    }

    /// Only from the first screen: whatever else is open is what they came for.
    private func welcomeBack() {
        let last = visits.record(model.today)
        if last != model.today { lastVisit = last }
        guard stage == .home else { return }
        if model.hasBeenAway(since: last) {
            usage.note(.comebackPromptShown)
            go(.comeback)
        } else if greeted.map({ Date.now.timeIntervalSince($0) > 3600 }) ?? true {
            companion.greet(model.profile.name, at: TimeOfDay(.now))
        }
        greeted = .now
    }

    // MARK: Habits

    private func addChosen(_ frequency: HabitFrequency = .daily, _ reminder: TimeOfDay? = nil) {
        model.add(chosen, frequency: frequency, reminder: reminder)
        chosen = []
    }

    private func edit(_ habit: Habit?) {
        editing = habit
        editorOrigin = stage
        go(.edit)
    }

    private func save(_ habit: Habit, firstStep: String?) {
        guard model.save(habit, firstStep: firstStep) else { return }
        // They just asked for one, so they want them again.
        if habit.reminderTime != nil && habit.reminderTime != editing?.reminderTime {
            preferences.isReminding = true
            usage.note(.reminderEnabled)
        }
        if let editing, (editing.frequency, editing.reminderTime) != (habit.frequency, habit.reminderTime) {
            usage.note(.habitRescheduled)
        }
        // When starting out, what was picked on the screen before comes along.
        if editorOrigin == .choose { addChosen() }
        let isToday = model.focusID == habit.id
        if editing == nil && isToday { companion.meet(habit) }
        switch editorOrigin {
        case .choose: afterChoosing()
        case .pool: go(isToday ? .pool : .home)
        default: go(editorOrigin)
        }
    }

    private func delete(_ habit: Habit) {
        guard model.delete(habit) else { return }
        if model.all.isEmpty { go(.choose) } else { go(editorOrigin == .habits ? .habits : .home) }
    }

    /// Goes to what a tapped reminder was about.
    private func showReminded() {
        let ids = reminders.opened
        guard !ids.isEmpty else { return }
        reminders.opened = []
        usage.note(.reminderOpened)
        // Not at the cost of something half written, or just begun.
        guard stage != .edit && stage != .signIn && stage != .start else { return }
        model.refresh()
        let habits = model.habits.filter { ids.contains($0.id) }
        guard let habit = habits.first(where: { !model.isDone($0) }) ?? habits.first else { return }
        model.select(habit.id)
        go(.home)
    }

    /// Another device changed something, or the account's habits just arrived.
    private func showSynced() {
        withAnimation(PipMotion.reaction(reduceMotion: reduceMotion)) { model.load() }
        switch stage {
        case .welcome, .goals, .choose, .schedule: if !model.all.isEmpty { go(.home) }
        // They were busy on another device.
        case .comeback: if !model.hasBeenAway(since: lastVisit) { go(model.all.isEmpty ? .choose : .home) }
        case .home, .pool, .habits, .checkIn, .progress: if model.all.isEmpty { go(.choose) }
        case .edit:
            // Deleted on another device while it was open here.
            if let editing, !model.all.contains(where: { $0.id == editing.id }) {
                go(model.all.isEmpty ? .choose : .home)
            }
        case .start:
            if let starting, !model.all.contains(where: { $0.id == starting.id }) {
                go(model.all.isEmpty ? .choose : .home)
            }
        case .signIn, .settings, .me, .notifications, .account: break
        }
    }

    // MARK: Pip

    private func pip(_ size: CGSize) -> some View {
        let place = placement(size)
        let hop: CGFloat = reduceMotion ? 0 : 1
        return PipView(mood: companion.mood, width: place.width, coat: model.profile.coat)
            .keyframeAnimator(initialValue: 0.0, trigger: companion.hops) { pip, lift in
                pip.offset(y: -lift * hop)
            } keyframes: { _ in
                SpringKeyframe(26, duration: 0.18)
                SpringKeyframe(0, duration: 0.45, spring: .bouncy)
            }
            .position(place.centre)
            .animation(PipMotion.travel(reduceMotion: reduceMotion), value: model.focus.map(model.progress))
    }

    /// Pip glides to a new place, but sticks to the page while it scrolls.
    private func move(to new: CGRect) {
        let isScrolling = gapStage == stage && abs(new.height - gap.height) < 0.5
        gapStage = stage
        withAnimation(isScrolling ? nil : PipMotion.travel(reduceMotion: reduceMotion)) { gap = new }
    }

    private struct Placement: Equatable {
        let width: CGFloat
        let centre: CGPoint

        /// Puts `point`, a height on Pip's body, at `y` on the screen.
        init(width: CGFloat, putting point: CGFloat, at y: CGFloat, x: CGFloat) {
            self.width = width
            centre = CGPoint(x: x, y: y + (point - PipArt.centreY) * width / PipArt.width)
        }
    }

    private func placement(_ size: CGSize) -> Placement {
        let middle = size.width / 2
        switch stage {
        case .welcome:
            return Placement(width: size.width * 1.72, putting: PipArt.eyes, at: size.height * 0.42, x: middle)
        case .goals, .choose, .schedule, .signIn, .comeback, .home, .checkIn, .progress, .start, .settings, .me,
             .notifications, .account, .habits, .edit:
            // As large as the gap allows, looking over the panel's edge.
            let room = gap.height > 0 ? gap : CGRect(x: 0, y: size.height * 0.18, width: size.width, height: size.height * 0.3)
            let fitted = (room.height - 6) / (PipArt.top - PipArt.waist) * PipArt.width
            // Comes closer to keep somebody company.
            let widest = size.width * (stage == .start || stage == .comeback ? 1.15 : 0.9)
            return Placement(
                width: min(fitted, widest), putting: PipArt.waist, at: room.maxY, x: middle)
        case .pool:
            let width = size.width * 0.82
            let progress = model.focus.map(model.progress) ?? 0
            let chin = size.height * 0.80 - (PipArt.chin - PipArt.feet) * width / PipArt.width
            // Stands on the bottom until the water reaches the chin, then floats.
            return Placement(
                width: width, putting: PipArt.chin,
                at: min(chin, PoolLevel.y(progress: progress, height: size.height)), x: middle)
        }
    }
}

/// Shown instead of crashing, and without deleting anything, when the local
/// database or the app's configuration cannot be loaded.
struct LaunchFailedView: View {
    var body: some View {
        ContentUnavailableView(
            "Pip couldn't open",
            systemImage: "exclamationmark.triangle",
            description: Text("Nothing has been deleted. Try closing the app and opening it again.")
        )
    }
}

#if DEBUG
#Preview("New") { RootView(dependencies: .preview(withHistory: false)) }
#Preview("Home") { RootView(dependencies: .preview(withHistory: true)) }
#endif

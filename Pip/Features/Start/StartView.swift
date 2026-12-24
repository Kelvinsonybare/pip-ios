import SwiftUI

/// Makes beginning a habit as small as it can be: one tiny step, two minutes if
/// they help, and then the choice to go on or not.
struct StartView: View {
    private enum Phase: Equatable {
        case offer
        case underWay(HabitStart)
        /// The small step is done. The habit is not, unless they say so.
        case begun
    }

    let habit: Habit
    let model: DayModel
    let companion: PipCompanion
    /// Where Pip can stand.
    let gapChanged: (CGRect) -> Void
    let close: () -> Void
    /// To the habit itself.
    let goOn: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var phase = Phase.offer
    @State private var isTimed: Bool
    private let action: StartAction

    init(
        habit: Habit, model: DayModel, companion: PipCompanion, gapChanged: @escaping (CGRect) -> Void,
        close: @escaping () -> Void, goOn: @escaping () -> Void
    ) {
        self.habit = habit
        self.model = model
        self.companion = companion
        self.gapChanged = gapChanged
        self.close = close
        self.goOn = goOn
        action = model.firstStep(of: habit)
        _isTimed = State(initialValue: action.isTimed)
    }

    private var theme: HabitTheme { HabitTheme(category: habit.category) }

    /// The start that the clock is running for.
    private var timed: HabitStart? {
        if case .underWay(let start) = phase, isTimed { start } else { nil }
    }

    var body: some View {
        PageLayout {
            HStack(alignment: .top) {
                heading
                if phase == .offer {
                    RoundButton(symbol: "xmark", label: "Close") {
                        companion.withdraw()
                        close()
                    }
                }
            }
        } gap: {
            PipArea(companion: companion, gapChanged: gapChanged)
        } panel: {
            switch phase {
            case .offer: offer
            case .underWay(let start): underWay(start)
            case .begun: begun
            }
        }
        .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: phase)
        .sensoryFeedback(.success, trigger: phase) { _, new in new == .begun }
        .onAppear { companion.offerStart() }
        .task(id: timed) { await runTimer() }
        .onChange(of: timed) {
            // The screen may not go dark halfway.
            UIApplication.shared.isIdleTimerDisabled = timed != nil
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    @ViewBuilder private var heading: some View {
        switch phase {
        case .offer: PageHeading(title: "\(action.title)", detail: "That's all, to begin with.")
        case .underWay: PageHeading(title: "\(action.title)", detail: "Nothing else for now.")
        case .begun: PageHeading(title: "You started", detail: "Anything more is a bonus.")
        }
    }

    // MARK: Phases

    @ViewBuilder private var offer: some View {
        HStack(spacing: PipSpacing.small) {
            Text("Two-minute timer")
                .font(PipTypography.button)
                .foregroundStyle(PipColor.ink)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Toggle("Two-minute timer", isOn: $isTimed)
                .labelsHidden()
                .tint(theme.strong)
        }
        .frame(minHeight: 46)
        .padding(.bottom, PipSpacing.medium)
        CapsuleButton(title: "Start small") {
            if let start = model.begin(habit, .twoMinute) { phase = .underWay(start) }
        }
        QuietButton(title: "Do the whole thing") {
            if model.begin(habit, .full) != nil { goOn() }
        }
        .padding(.top, PipSpacing.xSmall)
    }

    @ViewBuilder private func underWay(_ start: HabitStart) -> some View {
        if isTimed {
            clock(StartTimer(started: start.startedAt))
                .padding(.bottom, PipSpacing.page)
        }
        CapsuleButton(title: "I did it") { finish(start, didStep: true) }
        QuietButton(title: "Stop") {
            if finish(start, didStep: false) { close() }
        }
        .padding(.top, PipSpacing.xSmall)
    }

    @ViewBuilder private var begun: some View {
        CapsuleButton(title: "Keep going", action: goOn)
        if !model.isDone(habit) {
            CapsuleButton(title: "I did the whole thing", isProminent: false) {
                model.complete(habit)
                close()
            }
            .padding(.top, PipSpacing.small)
        }
        QuietButton(title: "Stop here", action: close)
            .padding(.top, PipSpacing.xSmall)
    }

    /// A line that draws itself, in the habit's own handwriting.
    private func clock(_ timer: StartTimer) -> some View {
        TimelineView(.periodic(from: timer.started, by: reduceMotion ? 1 : 0.1)) { timeline in
            let left = Duration.seconds(timer.remaining(at: timeline.date).rounded(.up))
            VStack(spacing: PipSpacing.small) {
                Text(left.formatted(.time(pattern: .minuteSecond)))
                    .font(PipTypography.value)
                    .monospacedDigit()
                    .foregroundStyle(PipColor.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Squiggle(theme: theme, progress: timer.progress(at: timeline.date))
                    .frame(height: 44)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Time left")
            .accessibilityValue(left.formatted(.units(allowed: [.minutes, .seconds], width: .wide)))
            .accessibilityAddTraits(.updatesFrequently)
            .accessibilityIdentifier("clock")
        }
    }

    // MARK: Time

    private func runTimer() async {
        guard let start = timed else { return }
        let timer = StartTimer(started: start.startedAt)
        do {
            // These also pass while the phone sleeps.
            try await Task.sleep(for: .seconds(timer.length / 2 - timer.elapsed(at: .now)))
            companion.encourage()
            try await Task.sleep(for: .seconds(timer.remaining(at: .now)))
        } catch {
            return
        }
        if finish(start, didStep: true) { AccessibilityNotification.Announcement("Two minutes are up").post() }
    }

    /// - Returns: whether it was saved.
    @discardableResult
    private func finish(_ start: HabitStart, didStep: Bool) -> Bool {
        let seconds = isTimed ? Int(StartTimer(started: start.startedAt).elapsed(at: .now)) : nil
        guard model.finish(start, seconds: seconds, didStep: didStep) else { return false }
        if didStep { phase = .begun }
        return true
    }
}

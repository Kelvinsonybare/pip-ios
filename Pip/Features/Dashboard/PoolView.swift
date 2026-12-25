import SwiftUI

/// One habit, full screen: every tap pours a little more in, and Pip floats.
struct PoolView<Figure: View>: View {
    let habit: Habit
    let model: DayModel
    let size: CGSize
    let close: () -> Void
    let edit: () -> Void
    /// The clock was started.
    let timed: () -> Void
    /// Pip exactly as they stand behind the water, to be drawn again beneath
    /// the surface.
    @ViewBuilder let pip: Figure

    @Environment(\.reduceMotion) private var reduceMotion
    @State private var isFilled = false
    @State private var splash = 0.0

    private var value: Int { model.value(habit) }
    private var clock: MinuteClock? { model.clock?.habitID == habit.id ? model.clock : nil }
    private var isOnce: Bool { habit.goal == .once }
    private var theme: HabitTheme { habit.theme }

    var body: some View {
        ZStack(alignment: .topLeading) {
            water
            controls
        }
        .onAppear {
            withAnimation(PipMotion.travel(reduceMotion: reduceMotion).delay(reduceMotion ? 0 : 0.15)) {
                isFilled = true
            }
        }
        .onChange(of: value) {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.12)) {
                splash = 1
            } completion: {
                withAnimation(.easeOut(duration: 1.6)) { splash = 0 }
            }
        }
        .task(id: clock) {
            guard let clock else { return }
            // Also passes while the phone sleeps.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(max(clock.nextMinute.timeIntervalSinceNow, 0.05)))
                if !Task.isCancelled { model.tick() }
            }
        }
        .onChange(of: clock == nil) {
            // The screen may not go dark halfway.
            UIApplication.shared.isIdleTimerDisabled = clock != nil
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            model.stopClock()
        }
        .sensoryFeedback(trigger: value) { old, new in
            let target = habit.goal.target
            return old < target && new >= target
                ? SensoryFeedback.success : SensoryFeedback.impact(flexibility: .soft)
        }
    }

    private var water: some View {
        let level = isFilled ? PoolLevel.y(progress: model.progress(habit), height: size.height) : size.height
        return TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            let wave = Wave(level: level, height: 5 + 13 * splash, phase: time * 1.7)
            ZStack {
                // Hide Pip below the surface, then draw them again, shifted and
                // slightly wider, the way water bends what is in it.
                wave.fill(PipColor.background)
                pip
                    .scaleEffect(x: 1.035)
                    .offset(x: 5 + 2 * sin(time * 1.3))
                    .mask(wave)
                wave.fill(LinearGradient(
                    stops: [
                        .init(color: theme.deep.opacity(0.28), location: 0),
                        .init(color: theme.deep.opacity(0.55), location: 0.5),
                        .init(color: theme.deep.opacity(0.95), location: 1),
                    ],
                    startPoint: UnitPoint(x: 0.5, y: level / size.height), endPoint: .bottom))
                // A second swell just behind the first gives the surface depth.
                wave.surface(offset: 7, shift: 1.4)
                    .stroke(theme.deep.opacity(0.35), lineWidth: 1.5)
                wave.surface().stroke(.white.opacity(0.9), lineWidth: 2.5)
            }
        }
        .ignoresSafeArea()
        .contentShape(.rect)
        .onTapGesture { model.addStep(to: habit) }
        .animation(PipMotion.travel(reduceMotion: reduceMotion), value: value)
        .accessibilityElement()
        .accessibilityLabel(habit.name)
        .accessibilityValue(habit.goal.progress(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: model.addStep(to: habit)
            case .decrement: model.removeStep(from: habit)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("pool")
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                RoundButton(symbol: "chevron.left", label: "Back", action: close)
                Spacer()
                if value > 0 {
                    RoundButton(symbol: "arrow.uturn.backward", label: "Undo") { model.removeStep(from: habit) }
                        .transition(.scale.combined(with: .opacity))
                }
                RoundButton(symbol: "pencil", label: "Change habit", action: edit)
                    .padding(.leading, PipSpacing.xSmall)
            }
            .animation(PipMotion.reaction(reduceMotion: reduceMotion), value: value > 0)

            Group {
                Text(isOnce ? (value > 0 ? "Done" : "Ready?") : value.formatted())
                    .font(PipTypography.hero)
                    .foregroundStyle(PipColor.ink)
                    .contentTransition(.numericText(value: Double(value)))
                    .animation(.snappy, value: value)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.top, PipSpacing.small)
                    .padding(.bottom, -14)
                Text(isOnce ? habit.name : "of \(habit.goal.summary)")
                    .font(PipTypography.body)
                    .foregroundStyle(PipColor.inkSoft)
                Spacer()
                if value == 0 && clock == nil {
                    Text(isOnce ? "Tap when it's done" : "Tap to add \(habit.goal.step.formatted())")
                        .font(PipTypography.bubble)
                        .foregroundStyle(PipColor.ink)
                        .frame(maxWidth: .infinity)
                }
            }
            // Taps on the words belong to the water behind them.
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            if habit.goal.isTime {
                clockButton
                    .frame(maxWidth: .infinity)
                    .padding(.top, PipSpacing.medium)
            }
        }
        .padding(.horizontal, PipSpacing.page)
        .padding(.top, PipSpacing.small)
        .padding(.bottom, PipSpacing.medium)
    }
}

private extension PoolView {
    /// Counts the minutes, so that nobody has to.
    var clockButton: some View {
        Button {
            if clock == nil {
                model.startClock(for: habit)
                timed()
            } else {
                model.stopClock()
            }
        } label: {
            HStack(spacing: PipSpacing.small) {
                Image(systemName: clock == nil ? "play.fill" : "pause.fill")
                    .font(.system(size: 15, weight: .semibold))
                if let clock {
                    TimelineView(.periodic(from: clock.since, by: 1)) { timeline in
                        Text(Duration.seconds(clock.seconds(at: timeline.date)).formatted(.time(pattern: .minuteSecond)))
                            .monospacedDigit()
                    }
                } else {
                    Text("Start the clock")
                }
            }
            .font(PipTypography.button)
            .foregroundStyle(PipColor.onInk)
            .padding(.horizontal, PipSpacing.page)
            .frame(minHeight: 52)
            .background(PipColor.ink, in: Capsule())
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(clock == nil ? "Start the clock" : "Stop the clock")
        .accessibilityIdentifier("minutes")
    }
}

enum PoolLevel {
    /// Never quite empty, so there is always something to tap.
    static func y(progress: Double, height: CGFloat) -> CGFloat {
        height * (0.90 - 0.36 * progress)
    }
}

private struct Wave: Shape {
    var level: CGFloat
    var height: CGFloat
    let phase: Double

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(level, height) }
        set { (level, height) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        var path = surface().path(in: rect)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }

    func surface(offset: CGFloat = 0, shift: Double = 0) -> Surface {
        Surface(level: level + offset, height: height, phase: phase + shift)
    }

    struct Surface: Shape {
        var level: CGFloat
        var height: CGFloat
        let phase: Double

        var animatableData: AnimatablePair<CGFloat, CGFloat> {
            get { AnimatablePair(level, height) }
            set { (level, height) = (newValue.first, newValue.second) }
        }

        func path(in rect: CGRect) -> Path {
            var path = Path()
            for x in stride(from: rect.minX, through: rect.maxX + 4, by: 4) {
                let along = x / rect.width * 2 * .pi
                let y = level + height * (0.65 * sin(along * 1.1 + phase) + 0.35 * sin(along * 2.3 - phase * 1.4))
                if x == rect.minX { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
            return path
        }
    }
}

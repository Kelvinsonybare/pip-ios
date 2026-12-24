import SwiftUI

/// The whole app is one scene with Pip in it. Screens change around them; Pip
/// is never replaced, only moved.
struct RootView: View {
    enum Stage { case welcome, choose, signIn, home, pool, account }

    @State private var model: DayModel
    @State private var companion: PipCompanion
    @State private var stage: Stage
    @State private var gap = CGRect.zero
    private let accounts: AccountModel?
    private let events: AppEventBus

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    init(dependencies: AppDependencies) {
        let model = DayModel(repository: dependencies.habits)
        accounts = dependencies.accounts
        events = dependencies.events
        _model = State(initialValue: model)
        _companion = State(initialValue: PipCompanion(events: dependencies.events) { id in
            model.habits.first { $0.id == id }
        })
        _stage = State(initialValue: model.habits.isEmpty ? .welcome : .home)
    }

    var body: some View {
        GeometryReader { safe in
            let size = CGSize(
                width: safe.size.width,
                height: safe.size.height + safe.safeAreaInsets.top + safe.safeAreaInsets.bottom)
            ZStack {
                PipColor.background
                pip(size)
                screen(size, safe.safeAreaInsets)
            }
            .frame(width: size.width, height: size.height)
            .coordinateSpace(.named("root"))
            .ignoresSafeArea()
        }
        .alert("That didn't save", isPresented: $model.saveFailed) {
            Button("OK") {}
        } message: {
            Text("Your earlier progress is safe. Please try again.")
        }
        .onChange(of: scenePhase, initial: true) {
            guard scenePhase == .active else { return }
            model.refresh()
            accounts?.resume()
        }
        .task {
            for await event in events.events() where event == .habitsSynced { showSynced() }
        }
    }

    // MARK: Screens

    @ViewBuilder private func screen(_ size: CGSize, _ insets: EdgeInsets) -> some View {
        Group {
            switch stage {
            case .welcome:
                WelcomeView(start: { go(.choose) }, signIn: accounts.map { _ in { go(.signIn) } })
            case .choose:
                ChooseHabitsView(gapChanged: { gap = $0 }) { chosen in
                    model.add(chosen)
                    if !model.habits.isEmpty { go(accounts?.phase == .guest ? .signIn : .home) }
                }
            case .signIn:
                if let accounts {
                    SignInView(
                        accounts: accounts, isReturning: model.habits.isEmpty, gapChanged: { gap = $0 },
                        close: { go(model.habits.isEmpty ? .welcome : .home) }
                    ) {
                        model.load()
                        go(model.habits.isEmpty ? .choose : .home)
                    }
                }
            case .home:
                HomeView(
                    model: model, companion: companion, gapChanged: { gap = $0 }, open: { go(.pool) },
                    openAccount: accounts.map { accounts in
                        { go(accounts.phase == .guest ? .signIn : .account) }
                    })
            case .pool:
                if let habit = model.focus {
                    PoolView(habit: habit, model: model, size: size, close: { go(.home) }) { pip(size) }
                }
            case .account:
                if let accounts {
                    AccountView(
                        accounts: accounts, gapChanged: { gap = $0 }, close: { go(.home) }, signIn: { go(.signIn) }
                    ) {
                        model.load()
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
    }

    /// Another device changed something, or the account's habits just arrived.
    private func showSynced() {
        withAnimation(PipMotion.reaction(reduceMotion: reduceMotion)) { model.load() }
        switch stage {
        case .welcome, .choose: if !model.habits.isEmpty { go(.home) }
        case .home, .pool: if model.habits.isEmpty { go(.choose) }
        case .signIn, .account: break
        }
    }

    // MARK: Pip

    private func pip(_ size: CGSize) -> some View {
        let place = placement(size)
        let hop: CGFloat = reduceMotion ? 0 : 1
        return PipView(mood: stage == .choose || stage == .signIn ? .curious : companion.mood, width: place.width)
            .keyframeAnimator(initialValue: 0.0, trigger: companion.hops) { pip, lift in
                pip.offset(y: -lift * hop)
            } keyframes: { _ in
                SpringKeyframe(26, duration: 0.18)
                SpringKeyframe(0, duration: 0.45, spring: .bouncy)
            }
            .position(place.centre)
            .animation(PipMotion.travel(reduceMotion: reduceMotion), value: place)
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
        case .choose, .signIn, .home, .account:
            // As large as the gap allows, looking over the panel's edge.
            let room = gap.height > 0 ? gap : CGRect(x: 0, y: size.height * 0.18, width: size.width, height: size.height * 0.3)
            let fitted = (room.height - 6) / (PipArt.top - PipArt.waist) * PipArt.width
            return Placement(
                width: min(fitted, size.width * 0.9), putting: PipArt.waist, at: room.maxY, x: middle)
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

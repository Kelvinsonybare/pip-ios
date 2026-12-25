import Foundation
import Testing
@testable import Pip

private let monday = LocalDay("2026-01-05")!

@MainActor
struct PipCompanionTests {
    private static let reactions: [(PipMood, @Sendable (UUID) -> AppEvent)] = [
        (.happy, { .habitProgressed(habitID: $0, day: monday, value: 1) }),
        (.celebrating, { .habitCompleted(habitID: $0, day: monday) }),
        (.calm, { .habitCompletionUndone(habitID: $0, day: monday) }),
        (.starting, { .habitStarted(habitID: $0, kind: .full) }),
        (.happy, { .habitStartFinished(habitID: $0, completedStartAction: true) }),
        (.calm, { .habitStartFinished(habitID: $0, completedStartAction: false) }),
    ]
    private let naps = Naps()
    private let habit = Habit(name: "Read", category: "Learning", icon: "📖", startDate: LocalDay("2026-01-05")!)
    private let pip: PipCompanion

    init() {
        let known = habit
        pip = PipCompanion(events: AppEventBus(), pause: naps.pause) { _ in known }
    }

    @Test func cheersForAStartAndForStopping() {
        pip.react(to: .habitStarted(habitID: habit.id, kind: .twoMinute))
        #expect(pip.mood == .starting)
        #expect(pip.line == PipDialogue.starting)
        pip.react(to: .habitStartFinished(habitID: habit.id, completedStartAction: true))
        #expect(pip.mood == .happy)
        #expect(pip.line == PipDialogue.begun)
        pip.react(to: .habitStartFinished(habitID: habit.id, completedStartAction: false))
        #expect(pip.line == PipDialogue.stopped)
    }

    @Test func aCelebrationComesFirst() {
        pip.react(to: .habitCompleted(habitID: habit.id, day: habit.startDate))
        let line = pip.line
        pip.react(to: .habitStarted(habitID: habit.id, kind: .full))
        pip.react(to: .habitStartFinished(habitID: habit.id, completedStartAction: true))
        #expect(pip.mood == .celebrating)
        #expect(pip.line == line)
    }

    @Test func aDeclinedOfferIsForgotten() {
        pip.look(at: habit, isDone: false)
        let invitation = pip.line
        pip.offerStart()
        #expect(pip.line == PipDialogue.offer)
        pip.withdraw()
        pip.look(at: habit, isDone: false)
        #expect(pip.line == invitation)
    }

    @Test func everyReactionFollowsEveryOtherOneButACelebration() {
        for (before, first) in Self.reactions {
            for (after, second) in Self.reactions {
                let events = [first(habit.id), second(habit.id)]
                pip.react(to: .habitCompletionUndone(habitID: habit.id, day: monday))
                events.forEach { pip.react(to: $0) }
                // Only taking back what is being celebrated ends it early.
                let isKept = before == .celebrating && events[1] != .habitCompletionUndone(habitID: habit.id, day: monday)
                #expect(pip.mood == (isKept ? .celebrating : after), "\(events)")
                #expect(!pip.line.isEmpty)
            }
        }
    }

    @Test func aReactionEndsByItself() async {
        pip.react(to: .habitCompleted(habitID: habit.id, day: monday))
        await naps.wait(for: 1)
        #expect(naps.durations == [.seconds(2.6)])
        await naps.end(0)
        #expect(pip.mood == .waving)
    }

    @Test func anOldReactionDoesNotEndTheNewOne() async {
        pip.react(to: .habitProgressed(habitID: habit.id, day: monday, value: 1))
        await naps.wait(for: 1)
        pip.react(to: .habitCompleted(habitID: habit.id, day: monday))
        await naps.wait(for: 2)
        await naps.end(0)
        #expect(pip.mood == .celebrating)
        await naps.end(1)
        #expect(pip.mood == .waving)
    }

    @Test func keepsQuietCompanyWhileTheTimeRuns() async {
        pip.react(to: .habitStarted(habitID: habit.id, kind: .twoMinute))
        await naps.wait(for: 1)
        await naps.end(0)
        #expect(pip.mood == .calm)
        pip.react(to: .habitStartFinished(habitID: habit.id, completedStartAction: true))
        await naps.wait(for: 2)
        await naps.end(1)
        #expect(pip.mood == .waving)
    }

    @Test func whatIsNotForPipChangesNothing() {
        let (mood, line, hops) = (pip.mood, pip.line, pip.hops)
        for event in [
            AppEvent.habitCreated(habitID: habit.id), .habitUpdated(habitID: habit.id), .habitDeleted(habitID: habit.id),
            .checkedIn(day: monday, energy: .slow), .habitsSynced,
        ] { pip.react(to: event) }
        #expect(pip.mood == mood && pip.line == line && pip.hops == hops)
    }

    @Test func everyTapGetsAnAnswer() {
        var lines: Set<String> = []
        for count in 1...3 {
            pip.tickle()
            #expect(pip.hops == count)
            lines.insert(pip.line)
        }
        #expect(lines.count == 3)
        #expect(pip.mood == .happy)
    }

    @Test func nothingPipSaysIsAboutWhatWasMissed() {
        var lines = [
            PipDialogue.undone, PipDialogue.met, PipDialogue.dayOff, PipDialogue.offer, PipDialogue.starting,
            PipDialogue.halfway, PipDialogue.begun, PipDialogue.stopped, PipDialogue.welcomeBack,
        ]
        for energy in Energy.allCases { lines.append(PipDialogue.plan(energy)) }
        for trend in [History.Trend.fresh, .steady, .more] { lines.append(PipDialogue.lookBack(trend)) }
        for count in 1...3 { lines.append(PipDialogue.tickled(count)) }
        for suggestion in HabitSuggestion.all {
            let habit = suggestion.habit(startingOn: monday, createdAt: .now)
            lines += [PipDialogue.invitation(habit), PipDialogue.progress(habit), PipDialogue.done(habit)]
        }
        for line in lines {
            #expect((1...20).contains(line.count), "fits the bubble: \(line)")
            for word in ["miss", "fail", "streak", "lazy", "should", "behind", "again"] {
                #expect(!line.lowercased().contains(word), "\(line)")
            }
        }
    }
}

/// Pauses that end when the test says so.
@MainActor
private final class Naps {
    private(set) var durations: [Duration] = []
    private var sleepers: [UnsafeContinuation<Void, Never>?] = []

    func pause(_ duration: Duration) async {
        await withUnsafeContinuation { sleeper in
            durations.append(duration)
            sleepers.append(sleeper)
        }
    }

    func wait(for count: Int) async {
        while sleepers.count < count { await Task.yield() }
    }

    func end(_ index: Int) async {
        sleepers[index]?.resume()
        sleepers[index] = nil
        // Lets Pip react to that.
        for _ in 0..<20 { await Task.yield() }
    }
}

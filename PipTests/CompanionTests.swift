import Foundation
import Testing
@testable import Pip

private let monday = LocalDay("2026-01-05")!

@MainActor
struct PipCompanionTests {
    /// In the order of what matters more, with the least first.
    private static let reactions: [(PipMood, Int, @Sendable (UUID) -> AppEvent)] = [
        (.happy, 1, { .habitProgressed(habitID: $0, day: monday, value: 1) }),
        (.starting, 1, { .habitStarted(habitID: $0, kind: .full) }),
        (.happy, 1, { .habitStartFinished(habitID: $0, completedStartAction: true) }),
        (.idle, 1, { .habitStartFinished(habitID: $0, completedStartAction: false) }),
        (.happy, 2, { .habitCompleted(habitID: $0, day: monday) }),
        (.celebrating, 3, { _ in .badgeEarned(.firstStep) }),
    ]
    private let naps = Naps()
    private let day = Day()
    private let habit = Habit(name: "Read", category: "Learning", icon: "📖", startDate: LocalDay("2026-01-05")!)
    private let pip: PipCompanion

    init() {
        let (known, day) = (habit, day)
        pip = PipCompanion(
            events: AppEventBus(), around: .init(habit: { _ in known }, isDayDone: { day.isDone }), pause: naps.pause)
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

    @Test func onlyWhatMattersAsMuchCutsAReactionShort() {
        for (before, first, one) in Self.reactions {
            for (after, second, other) in Self.reactions {
                pip.react(to: .habitCompletionUndone(habitID: habit.id, day: monday))
                #expect(pip.mood == .idle, "taking something back ends any celebration")
                pip.react(to: one(habit.id))
                let line = pip.line
                pip.react(to: other(habit.id))
                #expect(pip.mood == (second >= first ? after : before), "\(one(habit.id)), \(other(habit.id))")
                if second < first { #expect(pip.line == line) }
            }
        }
    }

    @Test func theLastOneOfTheDayIsAMilestone() {
        pip.react(to: .habitCompleted(habitID: habit.id, day: monday))
        #expect(pip.mood == .happy && pip.cheers == 0)
        day.isDone = true
        pip.react(to: .habitCompleted(habitID: habit.id, day: monday))
        #expect(pip.mood == .celebrating && pip.cheers == 1)
        #expect(pip.line == PipDialogue.allDone)
    }

    @Test func theInvitationComesBackAfterAnOffer() {
        pip.look(at: habit, isDone: false)
        let invitation = pip.line
        pip.offerStart()
        #expect(pip.line == PipDialogue.offer)
        pip.look(at: habit, isDone: false)
        #expect(pip.line == invitation)
    }

    @Test func aReactionEndsByItself() async {
        pip.react(to: .habitCompleted(habitID: habit.id, day: monday))
        await naps.wait(for: 1)
        #expect(naps.durations == [.seconds(2.6)])
        await naps.end(0)
        #expect(pip.mood == .idle)
        #expect(pip.line == PipDialogue.done(habit), "the words stay")
    }

    @Test func anOldReactionDoesNotEndTheNewOne() async {
        pip.react(to: .habitProgressed(habitID: habit.id, day: monday, value: 1))
        await naps.wait(for: 1)
        pip.react(to: .habitCompleted(habitID: habit.id, day: monday))
        await naps.wait(for: 2)
        let line = pip.line
        await naps.end(0)
        pip.react(to: .habitProgressed(habitID: habit.id, day: monday, value: 1))
        #expect(pip.line == line, "still busy")
        await naps.end(1)
        #expect(pip.mood == .idle)
    }

    @Test func saysHelloFirstAndTheRestAfterwards() async {
        pip.look(at: habit, isDone: false)
        let invitation = pip.line
        pip.greet("Ada", at: TimeOfDay(hour: 9, minute: 0))
        #expect(pip.mood == .greeting && pip.line == "Morning, Ada!")
        pip.offerStart()
        pip.look(at: habit, isDone: false)
        #expect(pip.line == "Morning, Ada!", "one thing at a time")
        await naps.wait(for: 1)
        await naps.end(0)
        #expect(pip.mood == .idle && pip.line == invitation)
    }

    @Test func fallsAsleepWhenNobodyIsThereAndWakesUp() async {
        pip.settle(into: .idle, mayNap: true)
        await naps.wait(for: 1)
        await naps.end(0)
        #expect(pip.mood == .resting)
        pip.look(at: habit, isDone: false)
        #expect(pip.mood == .idle)
        await naps.wait(for: 2)
        await naps.end(1)
        pip.tap()
        #expect(pip.mood == .encouraging)
    }

    @Test func holdsThemselvesTheWayTheScreenAsks() async {
        for mood in [PipMood.curious, .thinking, .encouraging, .resting] {
            pip.settle(into: mood)
            #expect(pip.mood == mood)
        }
        pip.react(to: .habitCompleted(habitID: habit.id, day: monday))
        pip.settle(into: .curious)
        #expect(pip.mood == .happy, "a reaction goes on")
        await naps.wait(for: 1)
        await naps.end(0)
        #expect(pip.mood == .curious)
    }

    @Test func keepsQuietCompanyWhileTheTimeRuns() async {
        pip.settle(into: .encouraging)
        pip.react(to: .habitStarted(habitID: habit.id, kind: .twoMinute))
        await naps.wait(for: 1)
        await naps.end(0)
        #expect(pip.mood == .idle)
    }

    @Test func whatIsNotForPipChangesNothing() {
        let (mood, line, hops) = (pip.mood, pip.line, pip.hops)
        for event in [
            AppEvent.habitCreated(habitID: habit.id), .habitUpdated(habitID: habit.id), .habitDeleted(habitID: habit.id),
            .checkedIn(day: monday, energy: .slow), .profileChanged, .habitsSynced,
        ] { pip.react(to: event) }
        #expect(pip.mood == mood && pip.line == line && pip.hops == hops)
    }

    @Test func aTapHasAnIdeaAndThenItTickles() {
        var taps = 0
        pip.tapped = { taps += 1 }
        pip.look(at: habit, isDone: false)
        pip.tap()
        #expect(pip.mood == .encouraging && pip.line == "Read one page?")
        pip.tap()
        let tickled = pip.line
        pip.tap()
        #expect(pip.mood == .happy && pip.line != tickled)
        pip.look(at: habit, isDone: true)
        pip.tap()
        #expect(pip.mood == .celebrating, "once more")
        #expect(taps == 4 && pip.hops == 4)
    }

    @Test func nothingPipSaysIsAboutWhatWasMissed() {
        var lines = [
            PipDialogue.undone, PipDialogue.met, PipDialogue.dayOff, PipDialogue.offer, PipDialogue.starting,
            PipDialogue.halfway, PipDialogue.begun, PipDialogue.stopped, PipDialogue.welcomeBack, PipDialogue.allDone,
            PipDialogue.replay, PipDialogue.newCoat, PipDialogue.timing, PipDialogue.together,
        ]
        for energy in Energy.allCases { lines.append(PipDialogue.plan(energy)) }
        for trend in [History.Trend.fresh, .steady, .more] { lines.append(PipDialogue.lookBack(trend)) }
        for count in 1...3 { lines.append(PipDialogue.tickled(count)) }
        for count in 0..<5 { lines.append(PipDialogue.introduction(count)) }
        for badge in Badge.allCases { lines.append(PipDialogue.earned(badge)) }
        for hour in 0..<24 {
            for name in ["", "Ada", "Wolfeschlegelsteinhausen"] {
                lines.append(PipDialogue.greeting(name, at: TimeOfDay(hour: hour, minute: 0)))
            }
        }
        for suggestion in HabitSuggestion.all {
            let habit = suggestion.habit(startingOn: monday, createdAt: .now)
            lines += [
                PipDialogue.invitation(habit), PipDialogue.progress(habit), PipDialogue.done(habit),
                PipDialogue.suggestion(.of(habit)),
            ]
        }
        for line in lines {
            #expect((1...20).contains(line.count), "fits the bubble: \(line)")
            for word in ["miss", "fail", "streak", "lazy", "should", "behind", "again"] {
                #expect(!line.lowercased().contains(word), "\(line)")
            }
        }
    }
}

@MainActor
private final class Day { var isDone = false }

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

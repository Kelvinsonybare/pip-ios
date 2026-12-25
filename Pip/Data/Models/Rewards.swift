import Foundation

/// Something worth being proud of. Once earned it stays. The same ones are in the
/// database's `achievements`.
enum Badge: String, CaseIterable, Codable, Sendable {
    case firstStep = "first_step"
    case gettingStarted = "getting_started"
    case littleByLittle = "little_by_little"
    case consistencyClub = "consistency_club"

    var points: Int {
        switch self {
        case .firstStep, .gettingStarted: 20
        case .littleByLittle, .consistencyClub: 30
        }
    }
}

/// Points, and what they were for. The database hands out the ones that count, by
/// the same rules (`private.reward_completion` and its neighbours); the app works
/// them out as well, so that they show up at once and without a connection.
struct Reward: Identifiable, Equatable, Sendable {
    enum Kind: Hashable, Sendable { case completion, start, badge(Badge) }

    /// The completion or the start that earned it, so nothing earns twice.
    let id: UUID
    let kind: Kind
    let points: Int
    /// The day it was for. A start has none.
    let day: LocalDay?

    static func badge(_ badge: Badge, on day: LocalDay) -> Reward {
        Reward(id: id(badge), kind: .badge(badge), points: badge.points, day: day)
    }

    static func id(_ badge: Badge) -> UUID {
        UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)).id(for: badge.rawValue)
    }
}

/// Must stay the same as the triggers in the database.
enum RewardRules {
    /// For a habit that was just finished.
    /// - Parameter entry: the day, with its value at or past the goal.
    static func finishing(_ entry: HabitEntry, known: [Reward]) -> Reward? {
        let isFull = known.count { $0.kind == .completion && $0.day == entry.day } >= 10
        guard !isFull, !known.contains(where: { $0.id == entry.id }) else { return nil }
        return Reward(id: entry.id, kind: .completion, points: 10, day: entry.day)
    }

    /// For doing the first step, once in twelve hours for each habit.
    /// - Parameter starts: of the same habit.
    static func starting(_ start: HabitStart, starts: [HabitStart], known: [Reward]) -> Reward? {
        let rewarded = Set(known.filter { $0.kind == .start }.map(\.id))
        let isRecent = starts.contains {
            rewarded.contains($0.id) && abs($0.startedAt.timeIntervalSince(start.startedAt)) < 12 * 3600
        }
        guard start.completedStartAction, !isRecent else { return nil }
        return Reward(id: start.id, kind: .start, points: 5, day: nil)
    }

    /// The badges that finishing `habit` on `day` brought.
    /// - Parameters:
    ///   - known: including the reward for that.
    ///   - doneThisWeek: on how many days of that week the habit was finished.
    static func badges(known: [Reward], habit: Habit, doneThisWeek: Int, on day: LocalDay) -> [Reward] {
        let done = known.filter { $0.kind == .completion }
        let earned = Set(known.map(\.id))
        return Badge.allCases.filter { badge in
            guard !earned.contains(Reward.id(badge)) else { return false }
            return switch badge {
            case .firstStep: !done.isEmpty
            case .gettingStarted: Set(done.compactMap(\.day)).count >= 3
            case .littleByLittle: done.count >= 10
            case .consistencyClub: doneThisWeek >= habit.frequency.weeklyGoal
            }
        }.map { .badge($0, on: day) }
    }
}

extension HabitFrequency {
    /// How often is a good week. For a daily habit most days are enough.
    var weeklyGoal: Int {
        switch self {
        case .daily: 5
        case .weekdays(let days): days.count
        case .weeklyTarget(let times): times
        }
    }
}

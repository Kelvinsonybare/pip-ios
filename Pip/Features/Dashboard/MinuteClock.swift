import Foundation

/// Counts whole minutes for a habit that is measured in them. Goes by the time of
/// day, so it is still right after the app was in the background.
struct MinuteClock: Equatable, Sendable {
    static let minute: TimeInterval = {
        #if DEBUG
        // UI tests don't wait that long.
        if CommandLine.arguments.contains("-pip-quick") { return 3 }
        #endif
        return 60
    }()

    let habitID: UUID
    /// When the current minute began.
    private(set) var since: Date
    /// How many more minutes to count.
    private(set) var left: Int

    /// - Parameter limit: minutes to the goal; 0 when it is reached and somebody goes on.
    init(habitID: UUID, since: Date, limit: Int) {
        self.habitID = habitID
        self.since = since
        left = limit > 0 ? limit : 180
    }

    var isOver: Bool { left <= 0 }
    var nextMinute: Date { since.addingTimeInterval(Self.minute) }

    /// The seconds of the current minute, as a clock shows them.
    func seconds(at now: Date) -> Int { min(max(Int(now.timeIntervalSince(since)), 0), Int(Self.minute) - 1) }

    /// The whole minutes that have passed and were not counted yet.
    mutating func take(until now: Date) -> Int {
        let minutes = min(max(Int(now.timeIntervalSince(since) / Self.minute), 0), left)
        since = since.addingTimeInterval(Double(minutes) * Self.minute)
        left -= minutes
        return minutes
    }
}

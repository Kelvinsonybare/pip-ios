import Foundation

/// The things worth counting, to learn whether Pip helps people begin, go on and
/// come back. The database knows the same list and refuses anything else.
enum UsageEvent: String, CaseIterable, Sendable {
    case onboardingStarted = "onboarding_started"
    case onboardingCompleted = "onboarding_completed"
    case accountCreated = "account_created"
    case habitCreated = "habit_created"
    case habitUpdated = "habit_updated"
    case habitDeleted = "habit_deleted"
    case habitStarted = "habit_started"
    /// The first step was done.
    case habitInitiated = "habit_initiated"
    case habitCompleted = "habit_completed"
    case habitCompletionUndone = "habit_completion_undone"
    case habitRescheduled = "habit_rescheduled"
    case comebackPromptShown = "comeback_prompt_shown"
    case comebackActionSelected = "comeback_action_selected"
    case dailyCheckInCompleted = "daily_checkin_completed"
    case pipInteractionTriggered = "pip_interaction_triggered"
    case achievementUnlocked = "achievement_unlocked"
    case progressScreenViewed = "progress_screen_viewed"
    case reminderEnabled = "reminder_enabled"
    case reminderOpened = "reminder_opened"
}

/// That something happened on a day. There is nothing else in it: no names, no
/// amounts, and nothing about whose it is.
struct UsageRecord: Codable, Equatable, Sendable {
    let name: String
    let day: LocalDay
}

@MainActor
protocol UsageRemote: Sendable {
    func log(_ records: [UsageRecord], install: UUID, version: String) async throws
    func forget(install: UUID) async throws
}

/// Counts what is used, for people who chose to share that. Until they do it keeps
/// nothing, and when they stop it forgets everything, also on the server.
@MainActor
final class Usage {
    private struct Memory: Codable {
        /// Made up when sharing begins. Has nothing to do with an account.
        var install: UUID?
        var waiting: [UsageRecord] = []
        /// Numbers whose events the server still has to delete.
        var toForget: [UUID] = []
    }

    private static let key = "usage"
    private let remote: (any UsageRemote)?
    private let preferences: Preferences
    private let defaults: UserDefaults?
    private var memory: Memory { didSet { defaults?.set(try? JSONEncoder().encode(memory), forKey: Self.key) } }
    private var isSending = false

    /// - Parameter defaults: `nil` forgets everything afterwards. For tests and previews.
    init(remote: (any UsageRemote)?, events: AppEventBus, preferences: Preferences, defaults: UserDefaults?) {
        self.remote = remote
        self.preferences = preferences
        self.defaults = defaults
        memory = defaults?.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Memory.self, from: $0) } ?? Memory()
        let stream = events.events()
        // Ends by itself once this is gone.
        Task { [weak self] in
            for await event in stream {
                guard let self else { return }
                if let event = UsageEvent(event) { self.note(event) }
            }
        }
    }

    /// Whether there is anybody to share with.
    var isPossible: Bool { remote != nil }

    func note(_ event: UsageEvent) {
        guard isPossible, preferences.isSharingUsage else { return }
        if memory.install == nil { memory.install = UUID() }
        memory.waiting.append(UsageRecord(name: event.rawValue, day: LocalDay(.now)))
        // Without a connection for long, the oldest matter least.
        memory.waiting = Array(memory.waiting.suffix(200))
    }

    /// Call when sharing was turned off.
    func stop() {
        if let install = memory.install { memory.toForget.append(install) }
        memory.install = nil
        memory.waiting = []
        Task { await send() }
    }

    /// Call now and then, such as when the app is put away.
    func send() async {
        guard let remote, !isSending else { return }
        isSending = true
        defer { isSending = false }
        for install in memory.toForget where (try? await remote.forget(install: install)) != nil {
            memory.toForget.removeAll { $0 == install }
        }
        let records = memory.waiting
        guard let install = memory.install, !records.isEmpty else { return }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        guard (try? await remote.log(records, install: install, version: version)) != nil else { return }
        if memory.install == install {
            memory.waiting.removeFirst(min(records.count, memory.waiting.count))
        } else {
            // Stopped sharing while they were on their way.
            memory.toForget.append(install)
        }
    }
}

extension UsageEvent {
    /// `nil` for what is not counted.
    init?(_ event: AppEvent) {
        switch event {
        case .habitCreated: self = .habitCreated
        case .habitUpdated: self = .habitUpdated
        case .habitDeleted: self = .habitDeleted
        case .habitStarted: self = .habitStarted
        case .habitStartFinished(_, true): self = .habitInitiated
        case .habitCompleted: self = .habitCompleted
        case .habitCompletionUndone: self = .habitCompletionUndone
        case .checkedIn: self = .dailyCheckInCompleted
        case .badgeEarned: self = .achievementUnlocked
        case .habitStartFinished, .habitProgressed, .profileChanged, .habitsSynced: return nil
        }
    }
}

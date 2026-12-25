import Foundation
import SwiftData
import Supabase
import Testing
@testable import Pip

/// A phone: its own database, connected to a backend that phones can share.
@MainActor
private struct Phone {
    let app: AppDependencies
    let store: SyncStore
    private let container: ModelContainer

    init(_ backend: DemoBackend) throws {
        container = try PipModelContainer.make(.memory)
        app = AppDependencies(container: container, backend: backend, reminderCenter: DemoReminderCenter())
        store = SyncStore(context: ModelContext(container))
    }

    var habits: any HabitRepository { app.habits }
    var accounts: AccountModel { app.accounts! }

    func signIn(_ email: String = "pip@example.com") async throws {
        try await accounts.signIn(email: email, code: DemoBackend.code)
        try await accounts.fetchHabits()
        try await settle()
    }

    func sync() async throws {
        try await accounts.syncer.sync()
        try await settle()
    }

    func values(on day: LocalDay) throws -> [Int] {
        try habits.entries(from: day, through: day).map(\.value).sorted()
    }

    /// Lets the syncing that earlier changes set off come to its end.
    func settle() async throws {
        repeat { try await Task.sleep(for: .milliseconds(50)) } while accounts.syncer.status == .syncing
    }
}

@MainActor
struct SyncTests {
    private let backend = DemoBackend()
    private let monday = LocalDay("2026-01-05")!

    private func makeHabit(_ name: String = "Read") -> Habit {
        Habit(
            name: name, category: "Learning", icon: "📖", goal: .amount(10, unit: "Pages"), startDate: monday,
            createdAt: Date(timeIntervalSince1970: 1_767_600_000.25))
    }

    @Test func habitsFollowTheAccountToAnotherPhone() async throws {
        let habit = makeHabit()
        let old = try Phone(backend)
        try old.habits.create(habit)
        for value in 1...4 { try old.habits.log(habitID: habit.id, on: monday, value: value) }
        try old.habits.start(habitID: habit.id, kind: .twoMinute)
        try old.habits.setFirstStep("Open the book", habitID: habit.id)
        #expect(backend.rows.isEmpty, "nothing leaves the phone before signing in")
        try await old.signIn()
        #expect(old.accounts.syncer.status == .saved)
        #expect(backend.requests == 4, "one for each table")

        let new = try Phone(backend)
        try await new.signIn()
        #expect(try new.habits.habits() == [habit])
        #expect(try new.values(on: monday) == [4])
        #expect(try new.habits.starts(habitID: habit.id).count == 1)
        #expect(try new.habits.firstSteps().map(\.title) == ["Open the book"])
        #expect(try new.store.pendingCount() == 0)
    }

    @Test func aFirstStepCanBeChangedAndRemovedEverywhere() async throws {
        let habit = makeHabit()
        let (first, second) = (try Phone(backend), try Phone(backend))
        try first.habits.create(habit)
        try first.habits.setFirstStep("Open the book", habitID: habit.id)
        try await first.signIn()
        try await second.signIn()
        try second.habits.setFirstStep("Read one line", habitID: habit.id)
        try await second.settle()
        try await first.sync()
        #expect(try first.habits.firstSteps().map(\.title) == ["Read one line"])

        try first.habits.setFirstStep(nil, habitID: habit.id)
        try await first.settle()
        try await second.sync()
        #expect(try second.habits.firstSteps().isEmpty)
        #expect(try backend.stored().firstSteps.isEmpty)
        #expect(second.accounts.syncer.status == .saved)
    }

    @Test func aDayHasOneCheckInAcrossPhones() async throws {
        let (first, second) = (try Phone(backend), try Phone(backend))
        try first.habits.save(CheckIn(day: monday, energy: .ready))
        try await first.signIn()
        try await second.signIn()
        #expect(try second.habits.checkIn(on: monday)?.energy == .ready)

        try second.habits.save(CheckIn(day: monday, energy: .slow))
        try await second.settle()
        try await first.sync()
        #expect(try first.habits.checkIn(on: monday)?.energy == .slow)
        #expect(try first.habits.checkIn(on: monday.adding(days: 1)) == nil)
        #expect(try backend.stored().checkIns.count == 1)
        #expect(first.accounts.syncer.status == .saved)

        try await first.accounts.signOut()
        #expect(try first.habits.checkIn(on: monday) == nil)
    }

    @Test func changesMadeOfflineArriveLater() async throws {
        let phone = try Phone(backend)
        let habit = makeHabit()
        try phone.habits.create(habit)
        try await phone.signIn()

        backend.isOnline = false
        try phone.habits.log(habitID: habit.id, on: monday, value: 3)
        try await phone.settle()
        #expect(phone.accounts.syncer.status == .waiting(1))
        #expect(try backend.stored().completions.isEmpty)

        backend.isOnline = true
        try await phone.sync()
        #expect(phone.accounts.syncer.status == .saved)
        #expect(try backend.stored().completions.map(\.entry.value) == [3])
    }

    @Test func aChangeIsSentWithoutBeingAsked() async throws {
        let phone = try Phone(backend)
        let habit = makeHabit()
        try phone.habits.create(habit)
        try await phone.signIn()
        try phone.habits.log(habitID: habit.id, on: monday, value: 7)
        try await phone.settle()
        #expect(try backend.stored().completions.map(\.entry.value) == [7])
    }

    @Test func bothPhonesCanLogTheSameDay() async throws {
        let habit = makeHabit()
        let (first, second) = (try Phone(backend), try Phone(backend))
        try first.habits.create(habit)
        try await first.signIn()
        try await second.signIn()

        backend.isOnline = false
        try first.habits.log(habitID: habit.id, on: monday, value: 2)
        try second.habits.log(habitID: habit.id, on: monday, value: 5)
        try await first.settle()
        try await second.settle()
        backend.isOnline = true
        try await first.sync()
        try await second.sync()
        try await first.sync()
        #expect(try first.values(on: monday) == [5])
        #expect(try second.values(on: monday) == [5])
    }

    @Test func aHabitDeletedElsewhereStaysDeleted() async throws {
        var habit = makeHabit()
        let phone = try Phone(backend)
        try phone.habits.create(habit)
        try await phone.signIn()

        backend.delete(habit.id, from: .habits)
        habit.name = "Read more"
        try phone.habits.update(habit)
        try phone.habits.log(habitID: habit.id, on: monday, value: 1)
        try await phone.sync()
        #expect(try phone.habits.habits().isEmpty)
        #expect(try phone.values(on: monday).isEmpty)
        #expect(try backend.stored().habits.isEmpty)
        #expect(phone.accounts.syncer.status == .saved)
    }

    @Test func tapsDuringAnAnswerAreKept() async throws {
        let phone = try Phone(backend)
        let habit = makeHabit()
        try phone.habits.create(habit)
        try phone.habits.log(habitID: habit.id, on: monday, value: 1)
        try await phone.signIn()

        // The answer that is on its way still says 1.
        backend.whileFetching = { [backend, monday] in
            backend.whileFetching = nil
            try! phone.habits.log(habitID: habit.id, on: monday, value: 2)
        }
        try await phone.sync()
        #expect(try phone.values(on: monday) == [2])
        try await phone.settle()
        #expect(try backend.stored().completions.map(\.entry.value) == [2])
    }

    @Test func oneRefusedChangeDoesNotHoldUpTheRest() async throws {
        let (bad, good) = (makeHabit("Bad"), makeHabit("Good"))
        let phone = try Phone(backend)
        for habit in [bad, good] {
            try phone.habits.create(habit)
            try phone.habits.log(habitID: habit.id, on: monday, value: 1)
        }
        backend.refused = [bad.id]
        try await phone.signIn()
        #expect(try backend.stored().habits.map(\.habit.id) == [good.id])
        #expect(try backend.stored().completions.map(\.entry.habitID) == [good.id])
        #expect(phone.accounts.syncer.status == .waiting(2))
        #expect(try phone.habits.habits().count == 2, "still safe on the phone")
        #expect(try phone.values(on: monday) == [1, 1])

        backend.refused = []
        try await phone.sync()
        #expect(phone.accounts.syncer.status == .saved)
    }

    @Test func startingOverDoesNotDoubleTheSameHabits() async throws {
        let old = try Phone(backend)
        let habit = makeHabit()
        try old.habits.create(habit)
        try old.habits.log(habitID: habit.id, on: monday, value: 4)
        try await old.signIn()

        let new = try Phone(backend)
        let again = makeHabit()
        let tuesday = monday.adding(days: 1)
        try new.habits.create(again)
        try new.habits.setFirstStep("Open the book", habitID: again.id)
        try new.habits.create(makeHabit("Walk"))
        try new.habits.log(habitID: again.id, on: monday, value: 1)
        try new.habits.log(habitID: again.id, on: tuesday, value: 6)
        try await new.signIn()
        #expect(Set(try new.habits.habits().map(\.name)) == ["Read", "Walk"])
        #expect(try new.habits.habits().count == 2)
        #expect(try new.values(on: monday) == [4], "the higher count")
        #expect(try new.values(on: tuesday) == [6])
        #expect(try backend.stored().habits.count == 2)
        #expect(try backend.stored().firstSteps.map(\.step) == [HabitFirstStep(habitID: habit.id, title: "Open the book")])
        #expect(try backend.stored().completions.allSatisfy { $0.entry.habitID == habit.id })
        #expect(new.accounts.syncer.status == .saved)
    }

    @Test func habitsNeverReachAnotherPersonsAccount() async throws {
        let phone = try Phone(backend)
        try phone.habits.create(makeHabit())
        try await phone.signIn("one@example.com")
        let owner = try phone.store.owner()

        // The session ends by itself, and somebody else picks up the phone.
        backend.current = nil
        await #expect(throws: AccountError.unknown) { try await phone.accounts.fetchHabits() }
        #expect(phone.accounts.phase == .expired)
        #expect(phone.accounts.syncer.status == .signedOut)
        await #expect(throws: AccountError.otherAccount) { try await phone.signIn("two@example.com") }
        #expect(backend.current == nil)
        #expect(try phone.store.owner() == owner)
        #expect(try phone.habits.habits().count == 1)

        try await phone.signIn("one@example.com")
        #expect(phone.accounts.syncer.status == .saved)
    }

    @Test func signingOutClearsThePhoneAndKeepsTheAccount() async throws {
        let phone = try Phone(backend)
        try phone.habits.create(makeHabit())
        try await phone.signIn()
        #expect(try await phone.accounts.unsavedChanges() == 0)
        try await phone.accounts.signOut()
        #expect(phone.accounts.phase == .guest)
        #expect(try phone.habits.habits().isEmpty)
        #expect(try backend.stored().habits.count == 1)
        try await phone.signIn()
        #expect(try phone.habits.habits().count == 1)
    }

    @Test func signingOutOfflineAdmitsWhatWouldBeLost() async throws {
        let phone = try Phone(backend)
        let habit = makeHabit()
        try phone.habits.create(habit)
        try await phone.signIn()
        backend.isOnline = false
        try phone.habits.log(habitID: habit.id, on: monday, value: 3)
        #expect(try await phone.accounts.unsavedChanges() == 1)
        #expect(try phone.values(on: monday) == [3])
    }

    @Test func deletingTheAccountRemovesEverythingOnlyOnceItWorked() async throws {
        let phone = try Phone(backend)
        try phone.habits.create(makeHabit())
        try await phone.signIn()

        backend.isOnline = false
        await #expect(throws: AccountError.offline) { try await phone.accounts.deleteAccount() }
        #expect(try phone.habits.habits().count == 1)

        backend.isOnline = true
        try await phone.accounts.deleteAccount()
        #expect(try phone.habits.habits().isEmpty)
        #expect(backend.rows.isEmpty)
        #expect(phone.accounts.phase == .guest)
    }
}

/// `supabase/tests/sync.json` was accepted and returned by a real Supabase; see
/// `api_test.py`. These make sure that the app speaks the same language.
struct SupabaseFormatTests {
    private let fixture: [String: Any]

    init() throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../supabase/tests/sync.json").standardizedFileURL
        fixture = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    private var data: AccountData {
        get throws {
            try SyncJSON.decoder.decode(
                AccountData.self, from: JSONSerialization.data(withJSONObject: try #require(fixture["received"])))
        }
    }

    @Test func readsWhatSupabaseReturns() throws {
        let data = try data
        let habit = try #require(data.habits.first?.habit)
        #expect(habit.goal == .amount(10, unit: "Pages"))
        #expect(habit.frequency == .weekdays([.monday, .friday]))
        #expect(habit.reminderTime == "08:30")
        #expect(habit.isValid)
        #expect(abs(habit.createdAt.timeIntervalSince1970 - 1_767_598_200.25) < 0.001)
        let paused = try #require(data.habits.last?.habit)
        #expect(paused.goal == .once && paused.frequency == .daily && !paused.isActive)
        #expect(data.completions.first?.entry.value == 4)
        #expect(data.starts.first?.start.durationSeconds == 120)
        #expect(data.firstSteps.first?.step.title == "Open the book")
        #expect(data.checkIns.map(\.checkIn) == [CheckIn(day: LocalDay("2026-01-05")!, energy: .lowMotivation)])
    }

    @Test func sendsWhatSupabaseAccepts() throws {
        let data = try data
        // As text, so that a failure shows what is different.
        func text(_ json: Any?) throws -> String {
            String(decoding: try JSONSerialization.data(
                withJSONObject: try #require(json), options: [.sortedKeys, .prettyPrinted]), as: UTF8.self)
        }
        func text(rows: [some Encodable]) throws -> String {
            try text(JSONSerialization.jsonObject(with: SyncJSON.encoder.encode(rows)))
        }
        let sent = try #require(fixture["sent"] as? [String: Any])
        #expect(try text(rows: data.habits) == text(sent["habits"]))
        // Also proves that the id is worked out the same way everywhere.
        #expect(try text(rows: data.completions) == text(sent["completions"]))
        #expect(try text(rows: data.starts) == text(sent["starts"]))
        #expect(try text(rows: data.firstSteps) == text(sent["start_actions"]))
        #expect(try text(rows: data.checkIns) == text(sent["checkins"]))
    }

    @Test func tellsARefusedChangeFromATroubledServer() {
        func meaning(_ code: String?, _ table: SyncTable = .entries) -> SyncError? {
            SupabaseBackend.meaning(of: PostgrestError(code: code, message: ""), in: table) as? SyncError
        }
        #expect(meaning("23514") == .rejected("23514: "))
        #expect(meaning("42501") == .rejected("42501: "))
        #expect(meaning("23503") == .habitGone)
        #expect(meaning("23503", .checkIns) == nil)
        #expect(meaning("23503", .habits) == nil, "the account is gone, not the habit")
        for code in ["PGRST301", "53300", "57014", nil] { #expect(meaning(code) == nil) }
    }
}

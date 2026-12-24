import Foundation
import Testing
@testable import Pip

struct LocalDayTests {
    @Test func dependsOnTheTimeZone() {
        let instant = Date(timeIntervalSince1970: 1_767_225_600) // 2026-01-01 00:00 UTC
        #expect(LocalDay(instant, in: .gmt).description == "2026-01-01")
        #expect(LocalDay(instant, in: TimeZone(identifier: "America/New_York")!).description == "2025-12-31")
    }

    @Test(arguments: ["2026-02-29", "2026-13-01", "2026-1-1", "", "today"])
    func rejects(_ string: String) {
        #expect(LocalDay(string) == nil)
    }

    @Test func weekdaysUseISONumbers() {
        #expect(LocalDay("2026-01-05")!.weekday == .monday)
        #expect(LocalDay("2026-01-11")!.weekday == .sunday)
        #expect(LocalDay("2028-02-29")!.weekday == .tuesday)
    }
}

struct HabitScheduleTests {
    private let habit = Habit(
        name: "Run", category: "Fitness", icon: "🏃",
        frequency: .weekdays([.monday, .sunday]), startDate: LocalDay("2026-01-05")!)

    @Test func followsSelectedDaysFromTheStartDate() {
        #expect(habit.isScheduled(on: LocalDay("2026-01-05")!))
        #expect(!habit.isScheduled(on: LocalDay("2026-01-06")!))
        #expect(habit.isScheduled(on: LocalDay("2026-01-11")!))
        #expect(!habit.isScheduled(on: LocalDay("2026-01-04")!), "before the start date")
    }

    @Test func validatesLikeTheDatabase() {
        func isValid(_ change: (inout Habit) -> Void) -> Bool {
            var copy = habit
            change(&copy)
            return copy.isValid
        }
        #expect(isValid { _ in })
        #expect(isValid { $0.reminderTime = "23:59" })
        #expect(!isValid { $0.reminderTime = "24:00" })
        #expect(!isValid { $0.name = String(repeating: "a", count: 81) })
        #expect(!isValid { $0.icon = "" })
        #expect(!isValid { $0.frequency = .weekdays([]) })
        #expect(!isValid { $0.frequency = .weeklyTarget(8) })
    }
}

struct HabitGoalTests {
    @Test(arguments: [(1, 1), (6, 1), (12, 1), (30, 5), (3_000, 500), (10_000, 2_500)])
    func oneTapAddsASensibleAmount(target: Int, step: Int) {
        #expect(HabitGoal.amount(target, unit: "Steps").step == step)
    }
}

struct SupabaseConfigurationTests {
    private let url = "https://example.supabase.co"

    @Test func acceptsAPublishableKey() throws {
        let configuration = try SupabaseConfiguration(url: url, publishableKey: "sb_publishable_x")
        #expect(configuration.url.absoluteString == url)
    }

    @Test func refusesKeysThatBypassSecurity() {
        let payload = Data(#"{"role":"service_role"}"#.utf8).base64EncodedString()
            .replacingOccurrences(of: "=", with: "")
        for key in ["sb_secret_x", "header.\(payload).signature"] {
            #expect(throws: SupabaseConfiguration.ConfigurationError.privilegedKey) {
                try SupabaseConfiguration(url: url, publishableKey: key)
            }
        }
    }

    @Test func refusesABrokenSetup() {
        #expect(throws: SupabaseConfiguration.ConfigurationError.incomplete) {
            try SupabaseConfiguration(url: url, publishableKey: "")
        }
        // What an xcconfig leaves when `//` in the URL is read as a comment.
        #expect(throws: SupabaseConfiguration.ConfigurationError.invalidURL) {
            try SupabaseConfiguration(url: "https:", publishableKey: "sb_publishable_x")
        }
    }
}

struct ContrastTests {
    @Test func textMeetsWCAGAA() {
        for theme in HabitTheme.allCases {
            expect(PipPalette.ink, on: theme.softToken, atLeast: 4.5)
            expect(PipPalette.inkSoft, on: theme.softToken, atLeast: 4.5)
            expect(theme.strongToken, on: theme.softToken, atLeast: 3)
            expect(PipPalette.background, on: theme.strongToken, atLeast: 4.5)
        }
        for surface in [PipPalette.background, PipPalette.track] {
            expect(PipPalette.ink, on: surface, atLeast: 4.5)
            expect(PipPalette.inkSoft, on: surface, atLeast: 4.5)
        }
        expect(PipPalette.onInk, on: PipPalette.ink, atLeast: 4.5)
        expect(PipColorToken(light: 0xFFFFFF, dark: 0xFFFFFF), on: PipPalette.deepCoat, atLeast: 4.5)
    }

    private func expect(_ a: PipColorToken, on b: PipColorToken, atLeast minimum: Double) {
        #expect(ratio(a.light, b.light) >= minimum)
        #expect(ratio(a.dark, b.dark) >= minimum)
    }

    private func ratio(_ a: UInt32, _ b: UInt32) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    private func luminance(_ hex: UInt32) -> Double {
        func channel(_ shift: UInt32) -> Double {
            let value = Double((hex >> shift) & 0xFF) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
    }
}

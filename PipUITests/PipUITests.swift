import XCTest

/// Walks through the app the way a person would, taking a picture at each stop.
@MainActor
final class PipUITests: XCTestCase {
    private let app = XCUIApplication()
    /// Shared CI Macs can take many seconds to answer a single query.
    private let patience: TimeInterval = 30

    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testFirstRun() {
        launch("-pip-new")
        XCTAssert(app.buttons["Get started"].waitForExistence(timeout: patience))
        picture("1-welcome")

        app.buttons["Get started"].tap()
        let go = app.buttons["Let's go"]
        XCTAssert(go.waitForExistence(timeout: patience))
        XCTAssertFalse(go.isEnabled, "nothing chosen yet")
        for name in ["Water", "Read", "Call home"] {
            let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            tile.tap()
            XCTAssert(tile.wait(for: \.isSelected, toEqual: true, timeout: patience), "\(name) was not chosen")
        }
        picture("2-choose")

        go.tap()
        let later = app.buttons["Not now"]
        XCTAssert(later.waitForExistence(timeout: patience))
        picture("13-keep-safe")
        later.tap()
        XCTAssert(app.buttons["add"].waitForExistence(timeout: patience))
        XCTAssert(app.staticTexts["0 of 3 habits done today"].waitForExistence(timeout: patience))
        picture("3-first-day")
    }

    func testFillingUp() {
        launch("-pip-history")
        XCTAssert(app.buttons["add"].waitForExistence(timeout: patience))
        XCTAssert(app.staticTexts["1 of 4 habits done today"].exists)
        picture("4-home")

        app.buttons["week"].tap()
        let pool = app.descendants(matching: .any)["pool"]
        XCTAssert(pool.waitForExistence(timeout: patience))
        XCTAssertEqual(pool.value as? String, "2 of 6 Glasses")
        picture("5-pool-2")
        pool.tap()
        pool.tap()
        XCTAssertEqual(pool.value as? String, "4 of 6 Glasses")
        picture("6-pool-4")
        pool.tap()
        pool.tap()
        picture("7-pool-full", after: 0.8)
        app.buttons["Undo"].tap()
        XCTAssertEqual(pool.value as? String, "5 of 6 Glasses")

        app.buttons["Back"].tap()
        XCTAssert(app.buttons["add"].waitForExistence(timeout: patience))
        app.buttons["add"].tap()
        XCTAssert(app.staticTexts["2 of 4 habits done today"].waitForExistence(timeout: patience))
        picture("8-home-done", after: 0.8)

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Read'")).firstMatch.tap()
        picture("9-home-read")
    }

    func testStartingSmall() {
        app.launchArguments.append("-pip-quick")
        launch("-pip-history")
        let start = app.buttons["start"]
        XCTAssert(start.waitForExistence(timeout: patience))
        XCTAssertEqual(start.label, "Start small: Take one sip")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Read'")).firstMatch.tap()
        XCTAssert(start.wait(for: \.label, toEqual: "Start small: Read one page", timeout: patience))
        picture("29-home-start")
        start.tap()
        XCTAssert(app.buttons["Start small"].waitForExistence(timeout: patience))
        picture("30-offer")
        app.buttons["Start small"].tap()
        XCTAssert(app.descendants(matching: .any)["clock"].waitForExistence(timeout: patience))
        // The time runs out by itself.
        XCTAssert(app.buttons["Keep going"].waitForExistence(timeout: patience * 2))
        picture("32-started")
        app.buttons["Stop here"].tap()
        XCTAssert(app.staticTexts["1 of 4 habits done today"].waitForExistence(timeout: patience), "starting is not doing")

        start.tap()
        XCTAssert(app.buttons["Start small"].waitForExistence(timeout: patience))
        let timer = app.switches["Two-minute timer"]
        (timer.switches.firstMatch.exists ? timer.switches.firstMatch : timer).tap()
        app.buttons["Start small"].tap()
        XCTAssert(app.buttons["I did it"].waitForExistence(timeout: patience))
        XCTAssertFalse(app.descendants(matching: .any)["clock"].exists, "no timer")
        app.buttons["I did it"].tap()
        XCTAssert(app.buttons["I did the whole thing"].waitForExistence(timeout: patience))
        app.buttons["I did the whole thing"].tap()
        XCTAssert(app.staticTexts["2 of 4 habits done today"].waitForExistence(timeout: patience))
        XCTAssertFalse(start.exists, "nothing left to start")
    }

    func testLighterDay() {
        launch("-pip-history")
        let today = app.buttons["today"]
        XCTAssert(today.waitForExistence(timeout: patience))
        XCTAssertEqual(today.label, "How's today?")
        today.tap()
        let overwhelmed = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Feeling overwhelmed'")).firstMatch
        XCTAssert(overwhelmed.waitForExistence(timeout: patience))
        picture("35-check-in")
        overwhelmed.tap()
        XCTAssert(app.staticTexts["The rest can wait"].waitForExistence(timeout: patience))
        XCTAssertEqual(today.label, "Feeling overwhelmed")
        picture("36-lighter-day")
        app.buttons["Show all"].tap()
        XCTAssert(app.staticTexts["1 of 4 habits done today"].waitForExistence(timeout: patience))

        today.tap()
        let tiny = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Not very motivated'")).firstMatch
        XCTAssert(tiny.waitForExistence(timeout: patience))
        tiny.tap()
        XCTAssert(app.buttons["Start small"].waitForExistence(timeout: patience), "straight to one tiny step")
    }

    func testComingBack() {
        launch("-pip-away")
        XCTAssert(app.staticTexts["Good to see you"].waitForExistence(timeout: patience))
        picture("37-comeback")
        app.buttons["Read one page"].tap()
        XCTAssert(app.buttons["Start small"].waitForExistence(timeout: patience))
        app.buttons["Close"].tap()
        XCTAssert(app.staticTexts["0 of 4 habits done today"].waitForExistence(timeout: patience))
    }

    func testProgress() {
        launch("-pip-history")
        XCTAssert(app.buttons["Progress"].waitForExistence(timeout: patience))
        app.buttons["Progress"].tap()
        XCTAssert(app.staticTexts["Your progress"].waitForExistence(timeout: patience))
        picture("38-progress")
        app.buttons["Previous month"].tap()
        app.buttons["Read"].tap()
        XCTAssert(app.buttons["Read"].wait(for: \.isSelected, toEqual: true, timeout: patience))
        let invitation = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Look closer'")).firstMatch
        XCTAssert(invitation.waitForExistence(timeout: patience), "today is in another month")
        picture("39-progress-read")
        app.buttons["Close"].tap()
        XCTAssert(app.buttons["add"].waitForExistence(timeout: patience))
    }

    func testAccount() {
        launch("-pip-new")
        let returning = app.buttons["I already have a Pip"]
        XCTAssert(returning.waitForExistence(timeout: patience))
        returning.tap()
        XCTAssert(app.buttons["Continue with email"].waitForExistence(timeout: patience))
        picture("14-welcome-back")

        app.buttons["Continue with email"].tap()
        type("someone@example.com", into: "Email")
        picture("15-email")
        app.buttons["Send code"].tap()
        type("000000", into: "Code")
        app.buttons["Sign in"].tap()
        XCTAssert(app.staticTexts["problem"].waitForExistence(timeout: patience))
        picture("16-wrong-code")
        type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "123456", into: "Code")
        app.buttons["Sign in"].tap()

        XCTAssert(app.staticTexts["1 of 4 habits done today"].waitForExistence(timeout: patience), "their habits")
        app.buttons["Your account"].tap()
        XCTAssert(app.staticTexts["Everything is saved"].waitForExistence(timeout: patience))
        picture("17-account")

        app.buttons["Delete account"].tap()
        XCTAssert(app.alerts.buttons["Delete everything"].waitForExistence(timeout: patience))
        picture("18-delete")
        app.alerts.buttons["Cancel"].tap()
        app.buttons["Sign out"].tap()
        XCTAssert(app.buttons["Get started"].waitForExistence(timeout: patience))
    }

    func testOwnHabit() {
        launch("-pip-history")
        XCTAssert(app.buttons["New habit"].waitForExistence(timeout: patience))
        app.buttons["New habit"].tap()
        XCTAssert(app.buttons["Add habit"].waitForExistence(timeout: patience))
        XCTAssertFalse(app.buttons["Add habit"].isEnabled, "no name yet")
        type("Stretch\n", into: "Name")
        app.buttons["Fitness"].tap()
        app.buttons["Minutes"].tap()
        XCTAssert(app.staticTexts["target"].waitForExistence(timeout: patience))
        app.buttons["Less"].tap()
        XCTAssertEqual(app.staticTexts["target"].label, "9")
        type("Roll out the mat\n", into: "First step")
        let reminder = app.switches["Remind me"]
        // iOS may wrap the switch itself in one for the whole row.
        (reminder.switches.firstMatch.exists ? reminder.switches.firstMatch : reminder).tap()
        XCTAssert(app.datePickers.firstMatch.waitForExistence(timeout: patience), "a time to choose")
        picture("21-new-habit")
        app.buttons["Add habit"].tap()

        XCTAssert(app.staticTexts["1 of 5 habits done today"].waitForExistence(timeout: patience))
        XCTAssertEqual(app.buttons["start"].label, "Start small: Roll out the mat")
        picture("22-home-new")
        app.buttons["focus"].tap()
        XCTAssert(app.buttons["Change habit"].waitForExistence(timeout: patience))
        app.buttons["Change habit"].tap()
        XCTAssert(app.buttons["Pause"].waitForExistence(timeout: patience))
        XCTAssertEqual(app.textFields["Name"].value as? String, "Stretch")
        picture("23-change-habit")
        app.buttons["Pause"].tap()

        XCTAssert(app.staticTexts["1 of 4 habits done today"].waitForExistence(timeout: patience))
        app.buttons["All habits"].tap()
        let paused = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Stretch'")).firstMatch
        XCTAssert(paused.waitForExistence(timeout: patience))
        picture("24-habits")
        paused.tap()
        XCTAssert(app.buttons["Delete"].waitForExistence(timeout: patience))
        app.buttons["Delete"].tap()
        XCTAssert(app.alerts.buttons["Delete"].waitForExistence(timeout: patience))
        app.alerts.buttons["Delete"].tap()
        XCTAssert(paused.waitForNonExistence(timeout: patience))
    }

    func testFirstHabitIsTheirOwn() {
        launch("-pip-new")
        XCTAssert(app.buttons["Get started"].waitForExistence(timeout: patience))
        app.buttons["Get started"].tap()
        XCTAssert(app.buttons["Make your own"].waitForExistence(timeout: patience))
        app.buttons["Make your own"].tap()
        type("Vitamins\n", into: "Name")
        app.buttons["Add habit"].tap()
        XCTAssert(app.buttons["Not now"].waitForExistence(timeout: patience))
        app.buttons["Not now"].tap()

        XCTAssert(app.staticTexts["0 of 1 habits done today"].waitForExistence(timeout: patience))
        app.buttons["add"].tap()
        XCTAssert(app.staticTexts["1 of 1 habits done today"].waitForExistence(timeout: patience))
        picture("25-once-done")
        app.buttons["add"].tap()
        XCTAssert(app.staticTexts["0 of 1 habits done today"].waitForExistence(timeout: patience), "unticked")
    }

    func testDarkMode() {
        app.launchArguments.append("-pip-dark")
        launch("-pip-history")
        XCTAssert(app.buttons["week"].waitForExistence(timeout: patience))
        picture("10-dark-home")
        app.buttons["week"].tap()
        picture("11-dark-pool", after: 2)
        app.buttons["Back"].tap()
        let read = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Read'")).firstMatch
        XCTAssert(read.waitForExistence(timeout: patience))
        read.tap()
        app.buttons["start"].tap()
        XCTAssert(app.buttons["Start small"].waitForExistence(timeout: patience))
        app.buttons["Start small"].tap()
        XCTAssert(app.buttons["Stop"].waitForExistence(timeout: patience))
        picture("33-dark-two-minutes", after: 5)
        app.buttons["Stop"].tap()
        XCTAssert(app.buttons["Progress"].waitForExistence(timeout: patience))
        app.buttons["Progress"].tap()
        XCTAssert(app.buttons["Previous month"].waitForExistence(timeout: patience))
        picture("40-dark-progress")
        app.buttons["Close"].tap()
        XCTAssert(app.buttons["Your account"].waitForExistence(timeout: patience))
        app.buttons["Your account"].tap()
        XCTAssert(app.buttons["Not now"].waitForExistence(timeout: patience))
        picture("19-dark-sign-in")
        app.buttons["Not now"].tap()
        XCTAssert(app.buttons["All habits"].waitForExistence(timeout: patience))
        app.buttons["All habits"].tap()
        XCTAssert(read.waitForExistence(timeout: patience))
        read.tap()
        XCTAssert(app.buttons["Pause"].waitForExistence(timeout: patience))
        picture("26-dark-change-habit")
    }

    func testLargestText() {
        app.launchArguments += [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL",
        ]
        launch("-pip-history")
        XCTAssert(app.buttons["add"].waitForExistence(timeout: patience))
        picture("12-large-text")
        app.buttons["start"].tap()
        XCTAssert(app.buttons["Start small"].waitForExistence(timeout: patience))
        picture("34-large-offer")
        app.buttons["Close"].tap()
        XCTAssert(app.buttons["Your account"].waitForExistence(timeout: patience))
        app.buttons["today"].tap()
        XCTAssert(app.buttons["Skip"].waitForExistence(timeout: patience))
        picture("41-large-check-in")
        app.buttons["Skip"].tap()
        XCTAssert(app.buttons["Progress"].waitForExistence(timeout: patience))
        app.buttons["Progress"].tap()
        XCTAssert(app.buttons["Previous month"].waitForExistence(timeout: patience))
        picture("42-large-progress")
        app.buttons["Close"].tap()
        XCTAssert(app.buttons["Your account"].waitForExistence(timeout: patience))
        app.buttons["Your account"].tap()
        XCTAssert(app.buttons["Not now"].waitForExistence(timeout: patience))
        picture("20-large-sign-in")
        app.buttons["Not now"].tap()
        XCTAssert(app.buttons["focus"].waitForExistence(timeout: patience))
        app.buttons["focus"].tap()
        XCTAssert(app.buttons["Change habit"].waitForExistence(timeout: patience))
        app.buttons["Change habit"].tap()
        XCTAssert(app.textFields["Name"].waitForExistence(timeout: patience))
        picture("27-large-change-habit")
        app.swipeUp()
        picture("28-large-change-habit-end")
    }

    private func launch(_ argument: String) {
        app.launchArguments.append(argument)
        app.launch()
    }

    private func type(_ text: String, into field: String) {
        let field = app.textFields[field]
        XCTAssert(field.waitForExistence(timeout: patience), app.textFields.debugDescription)
        field.tap()
        field.typeText(text)
    }

    private func picture(_ name: String, after seconds: TimeInterval = 1.5) {
        Thread.sleep(forTimeInterval: seconds)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

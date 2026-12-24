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

    func testDarkMode() {
        app.launchArguments.append("-pip-dark")
        launch("-pip-history")
        XCTAssert(app.buttons["week"].waitForExistence(timeout: patience))
        picture("10-dark-home")
        app.buttons["week"].tap()
        picture("11-dark-pool", after: 2)
        app.buttons["Back"].tap()
        XCTAssert(app.buttons["Your account"].waitForExistence(timeout: patience))
        app.buttons["Your account"].tap()
        XCTAssert(app.buttons["Not now"].waitForExistence(timeout: patience))
        picture("19-dark-sign-in")
    }

    func testLargestText() {
        app.launchArguments += [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL",
        ]
        launch("-pip-history")
        XCTAssert(app.buttons["add"].waitForExistence(timeout: patience))
        picture("12-large-text")
        app.buttons["Your account"].tap()
        XCTAssert(app.buttons["Not now"].waitForExistence(timeout: patience))
        picture("20-large-sign-in")
    }

    private func launch(_ argument: String) {
        app.launchArguments.append(argument)
        app.launch()
    }

    private func type(_ text: String, into field: String) {
        let field = app.textFields[field]
        XCTAssert(field.waitForExistence(timeout: patience))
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

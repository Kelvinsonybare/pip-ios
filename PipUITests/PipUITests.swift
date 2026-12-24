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

    func testDarkMode() {
        app.launchArguments.append("-pip-dark")
        launch("-pip-history")
        XCTAssert(app.buttons["week"].waitForExistence(timeout: patience))
        picture("10-dark-home")
        app.buttons["week"].tap()
        picture("11-dark-pool", after: 2)
    }

    func testLargestText() {
        app.launchArguments += [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL",
        ]
        launch("-pip-history")
        XCTAssert(app.buttons["add"].waitForExistence(timeout: patience))
        picture("12-large-text")
    }

    private func launch(_ argument: String) {
        app.launchArguments.append(argument)
        app.launch()
    }

    private func picture(_ name: String, after seconds: TimeInterval = 1.5) {
        Thread.sleep(forTimeInterval: seconds)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

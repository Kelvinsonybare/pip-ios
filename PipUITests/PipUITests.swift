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

        app.buttons["Meet Pip"].tap()
        picture("53-meet-pip", after: 0.8)
        app.buttons["Get started"].tap()
        XCTAssert(app.buttons["More energy"].waitForExistence(timeout: patience))
        app.buttons["More energy"].tap()
        picture("54-goals")
        app.buttons["Next"].tap()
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
        XCTAssert(app.buttons["Morning"].waitForExistence(timeout: patience))
        app.buttons["Morning"].tap()
        picture("55-schedule")
        app.buttons["Looks good"].tap()
        let later = app.buttons["Not now"]
        XCTAssert(later.waitForExistence(timeout: patience))
        picture("13-keep-safe")
        later.tap()
        XCTAssert(app.buttons["Start small"].waitForExistence(timeout: patience), "straight to the first step")
        picture("56-first-start")
        app.buttons["Close"].tap()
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

    func testMinutes() {
        app.launchArguments.append("-pip-quick")
        launch("-pip-history")
        let call = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Call home'")).firstMatch
        XCTAssert(call.waitForExistence(timeout: patience))
        call.tap()
        app.buttons["focus"].tap()
        let clock = app.buttons["minutes"]
        XCTAssert(clock.waitForExistence(timeout: patience))
        clock.tap()
        XCTAssert(clock.wait(for: \.label, toEqual: "Stop the clock", timeout: patience))
        picture("60-minutes")
        let pool = app.descendants(matching: .any)["pool"]
        XCTAssert(pool.wait(for: \.stringValue, toEqual: "5 of 5 Minutes", timeout: patience * 2), "the minutes add up")
        XCTAssert(clock.wait(for: \.label, toEqual: "Start the clock", timeout: patience), "it stops at the goal")
    }

    func testYouAndPip() {
        launch("-pip-history")
        XCTAssert(app.buttons["Settings"].waitForExistence(timeout: patience))
        app.buttons["Settings"].tap()
        XCTAssert(app.buttons["notifications"].waitForExistence(timeout: patience))
        app.buttons["notifications"].tap()
        let summary = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Evening summary'")).firstMatch
        flip(summary)
        XCTAssert(summary.wait(for: \.stringValue, toEqual: "1", timeout: patience))
        picture("61-notifications")
        app.buttons["Back"].tap()
        XCTAssert(app.buttons["me"].waitForExistence(timeout: patience))
        app.buttons["me"].tap()
        XCTAssert(app.buttons["Mint coat"].waitForExistence(timeout: patience))
        picture("62-me")
        app.buttons["Mint coat"].tap()
        XCTAssert(app.buttons["Mint coat"].wait(for: \.isSelected, toEqual: true, timeout: patience))
        type("Ada\n", into: "Your name")
        picture("63-me-mint")
        app.buttons["Close"].tap()
        XCTAssert(app.buttons["notifications"].waitForExistence(timeout: patience))
        app.buttons["Close"].tap()
        XCTAssert(app.buttons["add"].waitForExistence(timeout: patience))
        picture("64-home-mint")
    }

    func testSettings() throws {
        launch("-pip-history")
        XCTAssert(app.buttons["Settings"].waitForExistence(timeout: patience))
        XCTAssertNotEqual(try middle(), try middle(after: 0.7), "Pip moves")

        app.buttons["Settings"].tap()
        XCTAssert(app.buttons["Dark"].waitForExistence(timeout: patience))
        picture("43-settings")
        XCTAssert(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Save a copy'")).firstMatch.exists)
        let animations = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Animations'")).firstMatch
        flip(animations)
        XCTAssert(animations.wait(for: \.stringValue, toEqual: "0", timeout: patience))
        app.buttons["Dark"].tap()
        XCTAssert(app.buttons["Dark"].wait(for: \.isSelected, toEqual: true, timeout: patience))
        app.buttons["Close"].tap()

        XCTAssert(app.buttons["add"].waitForExistence(timeout: patience))
        XCTAssertEqual(try middle(after: 2), try middle(after: 2), "nothing moves")
        // Everything still works without moving.
        app.buttons["week"].tap()
        let pool = app.descendants(matching: .any)["pool"]
        XCTAssert(pool.waitForExistence(timeout: patience))
        pool.tap()
        XCTAssertEqual(pool.value as? String, "3 of 6 Glasses")
        picture("46-still-pool", after: 2)
        XCTAssertEqual(try middle(), try middle(after: 2), "nor does the water")
    }

    /// A reminder from iOS itself, tapped once it arrives.
    func testReminderArrives() {
        app.launchArguments.append("-pip-real-reminders")
        launch("-pip-history")
        let phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = phone.buttons["Allow"]
        // Asked only once for each installation.
        if allow.waitForExistence(timeout: patience) { allow.tap() }
        XCTAssert(app.buttons["start"].waitForExistence(timeout: patience))
        XCTAssertEqual(app.buttons["start"].label, "Start small: Take one sip")
        XCUIDevice.shared.press(.home)

        let reminder = phone.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Just one bit?'")).firstMatch
        XCTAssert(reminder.waitForExistence(timeout: 240), "no reminder came")
        picture("47-reminder", of: phone, after: 1)
        reminder.tap()
        XCTAssert(app.wait(for: .runningForeground, timeout: patience))
        XCTAssert(app.buttons["start"].wait(for: \.label, toEqual: "Start small: Read one page", timeout: patience))
    }

    /// Apple's own checks: contrast, labels, tap areas, and text that is cut off or
    /// doesn't grow.
    /// What `reason` accepts is attached to the results instead.
    func testAccessibility() throws {
        var problems: [String] = []
        var accepted: [String] = []
        let aims = ["More energy", "Some calm", "Learn things", "Get things done", "Time together", "Know myself"]
        func reason(_ issue: XCUIAccessibilityAuditIssue) -> String? {
            // Titles such as "Remind me" are hidden, as the control itself has that name.
            guard let element = issue.element else { return "no place given" }
            switch issue.auditType {
            case .dynamicType where element.label.count <= 2:
                return "grows as far as a seventh of the screen allows, and VoiceOver reads the whole day"
            case .dynamicType where app.buttons["Pip says: \(element.label)"].exists:
                return "grows until it would cover Pip"
            case .contrast where aims.contains(element.label) && element.frame.height > 60:
                return "measured over the whole tile, with the faint line that is only decoration. " +
                    "ContrastTests has the text itself"
            case .contrast where element.frame.maxX > app.frame.maxX:
                return "runs off the screen"
            default: return nil
            }
        }
        func audit(_ screen: String) throws {
            // Until Pip and the screens have settled.
            Thread.sleep(forTimeInterval: 2)
            if try findProblems(on: screen) { return }
            // A slow Mac can't do all of it in the time that Apple gives, but it can
            // do one kind at a time.
            let kinds: [(String, XCUIAccessibilityAuditType)] = [
                ("contrast", .contrast), ("elements", .elementDetection), ("tap areas", .hitRegion),
                ("descriptions", .sufficientElementDescription), ("text sizes", .dynamicType),
                ("cut off text", .textClipped), ("traits", .trait),
            ]
            for (name, kind) in kinds {
                let start = Date()
                var isDone = false
                for _ in 1...3 where !isDone { isDone = try findProblems(on: screen, of: kind) }
                print("AUDIT \(screen), \(name): \(isDone ? "done" : "out of time") after \(Date().timeIntervalSince(start)) s")
                if !isDone { problems.append("\(screen): not checked for \(name), as it ran out of time") }
            }
        }
        /// Whether there was time for all of it.
        func findProblems(on screen: String, of kind: XCUIAccessibilityAuditType = .all) throws -> Bool {
            do {
                try app.performAccessibilityAudit(for: kind) { issue in
                    let element = issue.element.map { "\($0.elementType.rawValue) '\($0.label)' \($0.frame)" } ?? "?"
                    let problem = "\(screen): \(issue.compactDescription) \(element)"
                    if let reason = reason(issue) {
                        accepted.append("\(problem) – \(reason). \(issue.detailedDescription)")
                    } else if !problems.contains(problem) {
                        problems.append(problem)
                    }
                    return true
                }
                return true
            } catch let error as NSError where error.domain.hasSuffix("accessibilityAudit") && error.code == -56 {
                return false
            }
        }
        func tap(_ button: XCUIElement, toSee next: XCUIElement) {
            XCTAssert(button.waitForExistence(timeout: patience), "\(button)")
            button.tap()
            // The audit tries other text sizes, and a tap can land while the
            // screen is still changing back. A slow Mac needs a while to show it.
            if !next.waitForExistence(timeout: 15), button.exists { button.tap() }
            XCTAssert(next.waitForExistence(timeout: patience), "\(next)")
        }

        launch("-pip-history")
        XCTAssert(app.buttons["add"].waitForExistence(timeout: patience))
        try audit("home")
        let (home, close) = (app.buttons["add"], app.buttons["Close"])
        for (button, landmark, back, screen) in [
            (app.buttons["today"], app.buttons["Skip"], app.buttons["Skip"], "check-in"),
            (app.buttons["Progress"], app.buttons["Previous month"], close, "progress"),
            (app.buttons["start"], app.buttons["Start small"], close, "start"),
            (app.buttons["week"], app.buttons["Change habit"], app.buttons["Back"], "pool"),
        ] {
            tap(button, toSee: landmark)
            try audit(screen)
            tap(back, toSee: home)
        }
        tap(app.buttons["All habits"], toSee: close)
        try audit("habits")
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Read'")).firstMatch, toSee: app.textFields["Name"])
        try audit("editor")
        tap(close, toSee: app.buttons["New habit"])
        tap(close, toSee: home)
        tap(app.buttons["Settings"], toSee: app.buttons["account"])
        try audit("settings")
        tap(app.buttons["me"], toSee: app.textFields["Your name"])
        try audit("you and Pip")
        tap(close, toSee: app.buttons["notifications"])
        tap(app.buttons["notifications"], toSee: app.buttons["Back"])
        try audit("notifications")
        tap(app.buttons["Back"], toSee: app.buttons["account"])
        tap(app.buttons["account"], toSee: app.buttons["Not now"])
        try audit("sign in")

        app.terminate()
        app.launchArguments = []
        launch("-pip-new")
        tap(app.buttons["Get started"], toSee: app.buttons["More energy"])
        try audit("goals")
        tap(app.buttons["Skip"], toSee: app.buttons["More ideas"])
        try audit("choose")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Water'")).firstMatch.tap()
        tap(app.buttons["Let's go"], toSee: app.buttons["Looks good"])
        try audit("schedule")

        let notes = XCTAttachment(string: accepted.joined(separator: "\n"))
        notes.name = "Accepted"
        notes.lifetime = .keepAlways
        add(notes)
        print(accepted.map { "ACCEPTED \($0)" }.joined(separator: "\n"))
        XCTAssertEqual(problems, [], problems.joined(separator: "\n"))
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
        openAccount()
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
        app.buttons["Times a week"].tap()
        XCTAssert(app.staticTexts["times"].waitForExistence(timeout: patience))
        XCTAssertEqual(app.staticTexts["times"].label, "3 times a week")
        app.buttons["More choices"].tap()
        XCTAssert(app.buttons["Green"].waitForExistence(timeout: patience))
        app.buttons["Green"].tap()
        app.swipeUp()
        picture("59-more-choices")
        app.swipeDown()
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
        XCTAssert(app.buttons["Skip"].waitForExistence(timeout: patience))
        app.buttons["Skip"].tap()
        XCTAssert(app.buttons["Make your own"].waitForExistence(timeout: patience))
        app.buttons["Make your own"].tap()
        type("Vitamins\n", into: "Name")
        app.buttons["Add habit"].tap()
        XCTAssert(app.buttons["Not now"].waitForExistence(timeout: patience))
        app.buttons["Not now"].tap()
        XCTAssert(app.buttons["Start small"].waitForExistence(timeout: patience))
        app.buttons["Close"].tap()

        XCTAssert(app.staticTexts["0 of 1 habits done today"].waitForExistence(timeout: patience))
        app.buttons["add"].tap()
        picture("57-first-badge", after: 0.4)
        picture("71-cheer", after: 0.3)
        XCTAssert(app.staticTexts["1 of 1 habits done today"].waitForExistence(timeout: patience))
        // Until Pip has gone to rest.
        picture("25-once-done", after: 4)
        app.buttons["Settings"].tap()
        XCTAssert(app.buttons["me"].waitForExistence(timeout: patience))
        app.buttons["me"].tap()
        let points = app.staticTexts["points"]
        XCTAssert(points.waitForExistence(timeout: patience))
        XCTAssert(points.label.hasPrefix("30"), points.label)
        XCTAssertFalse(app.buttons["Mint coat, from 150 points"].isEnabled, "not yet")
        picture("58-me-new")
        app.buttons["Close"].tap()
        XCTAssert(app.buttons["me"].waitForExistence(timeout: patience))
        app.buttons["Close"].tap()
        XCTAssert(app.buttons["add"].waitForExistence(timeout: patience))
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
        XCTAssert(app.buttons["Settings"].waitForExistence(timeout: patience))
        app.buttons["Settings"].tap()
        XCTAssert(app.buttons["account"].waitForExistence(timeout: patience))
        picture("44-dark-settings")
        app.buttons["me"].tap()
        XCTAssert(app.buttons["Peach coat"].waitForExistence(timeout: patience))
        app.buttons["Peach coat"].tap()
        picture("68-dark-me", after: 3)
        app.buttons["Close"].tap()
        XCTAssert(app.buttons["account"].waitForExistence(timeout: patience))
        app.buttons["account"].tap()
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

    /// The largest size before the layouts change.
    func testLargerText() {
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
        app.launchArguments.append("-pip-wednesday")
        launch("-pip-history")
        XCTAssert(app.buttons["add"].waitForExistence(timeout: patience))
        picture("48-larger-home")
        assertOnOneLine("Wednesday", tallest: 70)
        app.buttons["Progress"].tap()
        XCTAssert(app.buttons["Previous month"].waitForExistence(timeout: patience))
        picture("49-larger-progress")
        app.buttons["Close"].tap()
        XCTAssert(app.buttons["All habits"].waitForExistence(timeout: patience))
        app.buttons["All habits"].tap()
        XCTAssert(app.buttons["New habit"].waitForExistence(timeout: patience))
        picture("50-larger-habits")
        app.buttons["Close"].tap()
        XCTAssert(app.buttons["Settings"].waitForExistence(timeout: patience))
        app.buttons["Settings"].tap()
        XCTAssert(app.buttons["account"].waitForExistence(timeout: patience))
        picture("51-larger-settings")
        app.buttons["me"].tap()
        XCTAssert(app.textFields["Your name"].waitForExistence(timeout: patience))
        picture("65-larger-me")
        app.buttons["Close"].tap()
        XCTAssert(app.buttons["notifications"].waitForExistence(timeout: patience))
        app.buttons["notifications"].tap()
        XCTAssert(app.buttons["Back"].waitForExistence(timeout: patience))
        picture("66-larger-notifications")
        // The description takes two lines here, for which the row has to grow.
        let switches = ["Evening summary", "Our week"].map { name in
            app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch.frame.midY
        }
        XCTAssertGreaterThan(switches[1] - switches[0], 66, "the rows run into each other")
        app.buttons["Back"].tap()
        XCTAssert(app.buttons["account"].waitForExistence(timeout: patience))
        app.buttons["account"].tap()
        XCTAssert(app.buttons["Not now"].waitForExistence(timeout: patience))
        picture("52-larger-sign-in")
    }

    func testLargestText() {
        app.launchArguments += [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launchArguments.append("-pip-wednesday")
        launch("-pip-history")
        XCTAssert(app.buttons["add"].waitForExistence(timeout: patience))
        picture("12-large-text")
        assertOnOneLine("Wednesday", tallest: 100)
        app.buttons["start"].tap()
        XCTAssert(app.buttons["Start small"].waitForExistence(timeout: patience))
        picture("34-large-offer")
        app.buttons["Close"].tap()
        XCTAssert(app.buttons["today"].waitForExistence(timeout: patience))
        app.buttons["today"].tap()
        XCTAssert(app.buttons["Skip"].waitForExistence(timeout: patience))
        picture("41-large-check-in")
        app.buttons["Skip"].tap()
        XCTAssert(app.buttons["Progress"].waitForExistence(timeout: patience))
        app.buttons["Progress"].tap()
        XCTAssert(app.buttons["Previous month"].waitForExistence(timeout: patience))
        picture("42-large-progress")
        app.buttons["Close"].tap()
        XCTAssert(app.buttons["Settings"].waitForExistence(timeout: patience))
        app.buttons["Settings"].tap()
        XCTAssert(app.buttons["account"].waitForExistence(timeout: patience))
        picture("45-large-settings")
        app.buttons["me"].tap()
        XCTAssert(app.textFields["Your name"].waitForExistence(timeout: patience))
        picture("67-large-me")
        app.buttons["Close"].tap()
        XCTAssert(app.buttons["account"].waitForExistence(timeout: patience))
        app.buttons["notifications"].tap()
        XCTAssert(app.buttons["Back"].waitForExistence(timeout: patience))
        picture("72-large-notifications")
        assertOnOneLine("Notifications", tallest: 100)
        app.buttons["Back"].tap()
        XCTAssert(app.buttons["account"].waitForExistence(timeout: patience))
        app.buttons["account"].tap()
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
        app.swipeUp()
        picture("28-large-change-habit-end")
    }

    func testLargestTextStartingOut() {
        app.launchArguments += [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        launch("-pip-new")
        XCTAssert(app.buttons["Get started"].waitForExistence(timeout: patience))
        app.buttons["Get started"].tap()
        XCTAssert(app.buttons["Skip"].waitForExistence(timeout: patience))
        picture("69-large-goals")
        app.buttons["Skip"].tap()
        let water = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Water'")).firstMatch
        XCTAssert(water.waitForExistence(timeout: patience))
        water.tap()
        app.buttons["Let's go"].tap()
        XCTAssert(app.buttons["Looks good"].waitForExistence(timeout: patience))
        picture("70-large-schedule")
    }

    /// One word, so a second line would mean that it was broken in two.
    private func assertOnOneLine(_ title: String, tallest: CGFloat) {
        let title = app.staticTexts[title]
        XCTAssert(title.waitForExistence(timeout: patience))
        XCTAssertLessThan(title.frame.height, tallest, "\(title.label) is broken in two")
        XCTAssertLessThanOrEqual(title.frame.maxX, app.frame.maxX - 23, "\(title.label) runs off the page")
    }

    private func openAccount() {
        XCTAssert(app.buttons["Settings"].waitForExistence(timeout: patience))
        app.buttons["Settings"].tap()
        XCTAssert(app.buttons["account"].waitForExistence(timeout: patience))
        app.buttons["account"].tap()
    }

    /// iOS may wrap the switch itself in one for the whole row.
    private func flip(_ row: XCUIElement) {
        XCTAssert(row.waitForExistence(timeout: patience))
        (row.switches.firstMatch.exists ? row.switches.firstMatch : row).tap()
    }

    /// The screen without the clock at the top and the line at the bottom.
    private func middle(after seconds: TimeInterval = 0) throws -> Data {
        Thread.sleep(forTimeInterval: seconds)
        let screen = try XCTUnwrap(app.screenshot().image.cgImage)
        let (width, height) = (CGFloat(screen.width), CGFloat(screen.height))
        let part = try XCTUnwrap(screen.cropping(to: CGRect(x: 0, y: height * 0.1, width: width, height: height * 0.84)))
        return try XCTUnwrap(UIImage(cgImage: part).pngData())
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

    private func picture(_ name: String, of shown: XCUIApplication? = nil, after seconds: TimeInterval = 1.5) {
        Thread.sleep(forTimeInterval: seconds)
        let attachment = XCTAttachment(screenshot: (shown ?? app).screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private extension XCUIElement {
    var stringValue: String? { value as? String }
}

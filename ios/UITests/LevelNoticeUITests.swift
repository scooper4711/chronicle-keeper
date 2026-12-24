import XCTest

/// The one-time notice about sessions that count differently since the app knows more adventures' levels (#202). The
/// demo shows it only for this launch argument, so no other test and no screenshot gets it.
final class LevelNoticeUITests: DemoAppTestCase {
    override var extraLaunchArguments: [String] { ["-showsLevelNotice"] }
    override var firstText: String { "Some XP Is Now Waiting" }

    /// The notice names the character and what changed. A session in it opens its page, and Back returns to the list.
    @MainActor
    func testTheNoticeOpensTheSessionsPageAndComesBack() {
        let pip = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == 'Pip Underbough, now level 1 instead of 2'"))
        XCTAssertTrue(pip.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("level-notice")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS '#6-06'")).firstMatch
        XCTAssertTrue(row.label.contains("Held until level 3"), row.label)
        row.tap()
        let waits = app.staticTexts["Waits for level 3, played at level 1"]
        XCTAssertTrue(waits.waitForExistence(timeout: 10), app.debugDescription)
        saveScreenshots("level-notice-session")
        // By its identifier: on an iPhone the system may shorten its title to "Back".
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the list is still there: \(app.debugDescription)")
        XCTAssertTrue(app.buttons["Done"].firstMatch.exists)
    }

    @MainActor
    func testDoneClosesTheNotice() {
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars[firstText].waitForNonExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Pip Underbough"].firstMatch.waitForExistence(timeout: 5))
    }
}

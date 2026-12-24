import XCTest

/// The one-time notice about sessions that count differently since the app knows more adventures' levels (#202). The
/// demo shows it only for this launch argument, so no other test and no screenshot gets it.
final class LevelNoticeUITests: DemoAppTestCase {
    override var extraLaunchArguments: [String] { ["-showsLevelNotice"] }
    override var firstText: String { "Some XP Is Now Waiting" }

    /// The notice names the character and what changed, and a session in it opens its page.
    @MainActor
    func testTheNoticeOpensTheSessionsPage() {
        let pip = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Pip Underbough' AND label CONTAINS 'now 4 XP less'"))
        XCTAssertTrue(pip.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("level-notice")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS '#6-06'")).firstMatch
        XCTAssertTrue(row.label.contains("Held until level 3"), row.label)
        row.tap()
        let waits = app.staticTexts["Waits for level 3, played at level 1"]
        XCTAssertTrue(waits.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.navigationBars[firstText].exists, "the notice closed")
    }

    @MainActor
    func testDoneClosesTheNotice() {
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars[firstText].waitForNonExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Pip Underbough"].firstMatch.waitForExistence(timeout: 5))
    }
}

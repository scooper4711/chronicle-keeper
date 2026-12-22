import XCTest

/// A session played with a pregen (R2.13): its page says so, and at which level.
final class PregenUITests: DemoAppTestCase {
    /// Valeria is at 1st level, so a pregen's Chronicle applies at once: the page says why.
    @MainActor
    func testASessionMarkedAsAPregenSaysHowItsCreditApplies() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS '#6-02'")).firstMatch
        scrollIntoView(row)
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        row.tap()
        let playedAs = app.descendants(matching: .any)["played-as"].firstMatch
        scrollIntoView(playedAs)
        XCTAssertTrue(playedAs.waitForExistence(timeout: 5), app.debugDescription)
        playedAs.tap()
        app.buttons["A Level 3 Pregen"].firstMatch.tap()
        let note = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'given to a 1st-level character'"))
        XCTAssertTrue(note.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("pregen")
    }
}

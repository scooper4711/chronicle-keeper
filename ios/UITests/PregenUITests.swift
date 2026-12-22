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
        let playedAs = element("played-as")
        scrollIntoView(playedAs)
        choose("A Level 3 Pregen", in: playedAs)
        let note = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'given to a 1st-level character'"))
        XCTAssertTrue(note.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("pregen")
    }

    /// Started at 3rd level, Valeria is below a level 4 pregen: the Chronicle waits, and says for which level.
    @MainActor
    func testAPregenChronicleAboveTheCharactersLevelWaits() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let startingLevel = element("starting-level")
        scrollIntoView(startingLevel)
        choose("Level 3", in: startingLevel)
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS '#6-02'")).firstMatch
        for _ in 0..<10 where !row.isHittable { app.swipeDown(velocity: .slow) }
        row.tap()
        let playedAs = element("played-as")
        scrollIntoView(playedAs)
        choose("A Level 4 Pregen", in: playedAs)
        let waits = app.staticTexts["Waits for level 4, played at level 3"]
        XCTAssertTrue(waits.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["4 XP awarded, not counted yet"].exists, app.debugDescription)
        saveScreenshots("pregen-waits")
    }

    @MainActor
    private func choose(_ option: String, in menu: XCUIElement) {
        XCTAssertTrue(menu.waitForExistence(timeout: 5), app.debugDescription)
        menu.tap()
        let item = app.buttons[option].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), app.debugDescription)
        item.tap()
    }
}

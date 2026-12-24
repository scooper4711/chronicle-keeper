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
        playedAs.tap()
        XCTAssertTrue(app.buttons["A Level 1 Pregen"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(app.buttons["A Level 2 Pregen"].firstMatch.exists, "there are no even-level pregens")
        app.buttons["A Level 3 Pregen"].firstMatch.tap()
        let note = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'given to a 1st-level character'"))
        XCTAssertTrue(note.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("pregen")
    }

    /// Morrow's GM credit for a 3rd- to 6th-level adventure applies at once, as she chose; held instead, it waits for
    /// level 3 (R2.13).
    @MainActor
    func testGMCreditForAFirstLevelCharacterAppliesNowOrWaits() {
        app.staticTexts["Morrow Ashgrove"].firstMatch.tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS '#6-14'")).firstMatch
        scrollIntoView(row)
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        row.tap()
        let note = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'GM credit given to a 1st-level'"))
        XCTAssertTrue(note.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        let applies = element("credit-timing")
        scrollIntoView(applies)
        saveScreenshots("credit-timing")
        choose("Hold Until Level 3", in: applies)
        let waits = app.staticTexts["Waits for level 3, played at level 1"]
        XCTAssertTrue(waits.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Not applied yet"].exists, app.debugDescription)
        saveScreenshots("credit-timing-held")
    }

    /// A pregen's Chronicle given to Valeria at 1st level applies at once; held by choice, it waits for the pregen's
    /// level and says so (R2.13).
    @MainActor
    func testAPregenGivenToAFirstLevelCharacterCanBeHeld() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS '#6-09'")).firstMatch
        scrollIntoView(row)
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        row.tap()
        let playedAs = element("played-as")
        scrollIntoView(playedAs)
        choose("A Level 3 Pregen", in: playedAs)
        let applies = element("credit-timing")
        scrollIntoView(applies)
        choose("Hold Until Level 3", in: applies)
        let note = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Played as a level 3 pregen'"))
        XCTAssertTrue(note.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("pregen-held-by-choice")
    }

    /// Started at 2nd level, Pip is below a level 3 pregen and earns too little to reach 3rd: the Chronicle of the
    /// #6-02 she played waits, and says for which level. (Valeria's later sessions would catch her up, and apply
    /// it; the other #6-02 row is her repeated GM credit, which takes no mark.)
    @MainActor
    func testAPregenChronicleAboveTheCharactersLevelWaits() {
        app.staticTexts["Pip Underbough"].firstMatch.tap()
        // At the foot of the page, past what `scrollIntoView` swipes on an iPhone.
        let startingLevel = element("starting-level")
        let clearOfTheStatusBar = app.windows.firstMatch.frame.maxY * 0.7
        for _ in 0..<15 where !startingLevel.exists || startingLevel.frame.midY > clearOfTheStatusBar {
            app.swipeUp()
        }
        choose("Level 2", in: startingLevel)
        let played = NSPredicate(format: "label CONTAINS '#6-02' AND NOT label CONTAINS 'Replay'")
        let row = app.buttons.matching(played).firstMatch
        for _ in 0..<10 where !row.isHittable { app.swipeDown(velocity: .slow) }
        row.tap()
        let playedAs = element("played-as")
        scrollIntoView(playedAs)
        choose("A Level 3 Pregen", in: playedAs)
        let waits = app.staticTexts["Waits for level 3, played at level 2"]
        XCTAssertTrue(waits.waitForExistence(timeout: 5), app.debugDescription)
        let notCounted = NSPredicate(format: "label ENDSWITH 'XP awarded, not counted yet'")
        XCTAssertTrue(app.staticTexts.matching(notCounted).firstMatch.exists, app.debugDescription)
        XCTAssertTrue(app.staticTexts["Not applied yet"].exists, app.debugDescription)
        saveScreenshots("pregen-waits")
    }

    /// Valeria played #6-09 (levels 3 to 6) at 1st level, so its credit waits; she lets it count when played, and the
    /// page and her list say so in words (R2.13).
    @MainActor
    func testAHeldSessionCanCountWhenPlayedAndSaysSo() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS '#6-09'")).firstMatch
        scrollIntoView(row)
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        let flagInTheList = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '(counted at level 1)'"))
        XCTAssertFalse(flagInTheList.firstMatch.exists, app.debugDescription)
        row.tap()
        let applies = element("credit-timing")
        scrollIntoView(applies)
        choose("When Played", in: applies)
        let flag = app.staticTexts["Counted at level 1, below this adventure's levels (3–6)."]
        XCTAssertTrue(flag.waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("counted-when-played")
        app.buttons["BackButton"].firstMatch.tap()
        scrollIntoView(flagInTheList.firstMatch)
        XCTAssertTrue(flagInTheList.firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(flagInTheList.count, 1, app.debugDescription)
        saveScreenshots("counted-when-played-list")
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

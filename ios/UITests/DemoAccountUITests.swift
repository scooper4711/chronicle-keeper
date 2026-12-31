import XCTest

/// Drives the app in the demo account on iPhone and iPad: the characters, one character's details, and the account
/// menu. Run with `make uitest` or `make iphone-uitest`; with SCREENSHOT_DIR set, each test saves screenshots there in
/// portrait and landscape.
final class DemoAccountUITests: DemoAppTestCase {
    @MainActor
    func testTheSidebarListsTheCharactersByCampaign() {
        XCTAssertTrue(app.staticTexts["Pathfinder Society (2nd Edition)"].exists, app.debugDescription)
        XCTAssertTrue(app.staticTexts["Starfinder Society (2nd Edition)"].exists, app.debugDescription)
        saveScreenshots("characters")
    }

    @MainActor
    func testChoosingACharacterShowsTheirReputationAndAdventures() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Reputation"].waitForExistence(timeout: 5), app.debugDescription)
        let adventures = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Adventures ('")).firstMatch
        XCTAssertTrue(adventures.exists, app.debugDescription)
        saveScreenshots("character")
    }

    @MainActor
    func testFoldingTheReputationLeavesOneLine() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let reputation = app.buttons["Reputation"]
        XCTAssertTrue(reputation.waitForExistence(timeout: 5), app.debugDescription)
        reputation.tap()
        // The line reads EA 14 · HH 22 · Fame 41; VoiceOver gets the names in full.
        let line = app.staticTexts["Envoy's Alliance 14, Horizon Hunters 22, Fame 41"]
        XCTAssertTrue(line.waitForExistence(timeout: 5), app.debugDescription)
        reputation.tap() // unfolded again: the choice outlives the app, and the other tests want the tiles
        XCTAssertTrue(line.waitForNonExistence(timeout: 5), app.debugDescription)
    }

    @MainActor
    func testASectionFoldsAwayAndBack() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let boons = app.buttons["Boons (2)"]
        scrollIntoView(boons)
        XCTAssertTrue(boons.waitForExistence(timeout: 5), app.debugDescription)
        let open = app.buttons["Open"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10), app.debugDescription)
        boons.tap()
        XCTAssertEqual(boons.value as? String, "Collapsed")
        XCTAssertTrue(open.waitForNonExistence(timeout: 5), app.debugDescription)
        saveScreenshots("boons-collapsed")
        boons.tap()
        XCTAssertEqual(boons.value as? String, "Expanded")
        XCTAssertTrue(open.waitForExistence(timeout: 5), app.debugDescription)
    }

    @MainActor
    func testACharactersBoonsCanBeOpened() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let boons = app.buttons["Boons (2)"]
        XCTAssertTrue(boons.waitForExistence(timeout: 5), app.debugDescription)
        let open = app.buttons["Open"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10),
                      "the demo boon PDFs did not download: \(app.debugDescription)")
        app.swipeUp()
        app.swipeUp()
        saveScreenshots("boons")
        open.tap()
        XCTAssertTrue(app.otherElements["QLPreviewControllerView"].waitForExistence(timeout: 5)
                      || app.navigationBars.count > 1, app.debugDescription)
    }

    @MainActor
    func testRewardsWaitingToBeClaimedAreSignaled() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let sparkle = app.buttons["claim-sparkle"].firstMatch
        XCTAssertTrue(sparkle.waitForExistence(timeout: 10),
                      "the demo's free rewards were not found: \(app.debugDescription)")
        saveScreenshots("claim-sparkles")
        let ready = app.staticTexts["Ready to Claim (3)"]
        scrollIntoView(ready)
        XCTAssertTrue(ready.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["claim-on-paizo"].firstMatch.exists, app.debugDescription)
        saveScreenshots("ready-to-claim")
    }

    @MainActor
    func testAnAdventuresChronicleMenuNamesItsActions() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        scrollIntoView(app.buttons["session-details"].firstMatch)
        let chronicle = app.buttons["Attach chronicle sheet"].firstMatch
        XCTAssertTrue(chronicle.waitForExistence(timeout: 5), app.debugDescription)
        scrollIntoView(chronicle)
        chronicle.tap()
        XCTAssertTrue(app.buttons["Attach PDF…"].waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("chronicle-menu")
    }

    @MainActor
    func testAnAdventureOpensItsSessionWithTheChronicleSheet() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let adventure = app.buttons["session-details"].firstMatch
        XCTAssertTrue(adventure.waitForExistence(timeout: 5), app.debugDescription)
        scrollIntoView(adventure)
        adventure.tap()
        XCTAssertTrue(app.staticTexts["Chronicle Sheet"].waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("session")
        let sheet = app.buttons["chronicle-sheet-pages"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 10),
                      "the demo chronicle sheet did not show: \(app.debugDescription)")
        scrollIntoView(sheet)
        saveScreenshots("session-sheet")
    }

    /// The demo's sheet names another character: the warning shows, the confirmation has what was read, and the
    /// warning can be cleared.
    @MainActor
    func testAChronicleSheetsWarningIsCheckedAndCleared() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let adventure = app.buttons["session-details"].firstMatch
        XCTAssertTrue(adventure.waitForExistence(timeout: 5), app.debugDescription)
        scrollIntoView(adventure)
        adventure.tap()
        let clear = app.buttons["Clear Warning"].firstMatch
        XCTAssertTrue(clear.waitForExistence(timeout: 5),
                      "the demo sheet's warning did not show: \(app.debugDescription)")
        saveScreenshots("sheet-warning")
        app.buttons["sheet-reading-edit"].firstMatch.tap()
        let number = app.textFields["sheet-field-characterNumber"]
        XCTAssertTrue(number.waitForExistence(timeout: 10), app.debugDescription)
        let filled = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == '123456-2002'"), object: number)
        XCTAssertEqual(XCTWaiter.wait(for: [filled], timeout: 10), .completed, app.debugDescription)
        saveScreenshots("sheet-confirmation")
        app.buttons["sheet-keep"].firstMatch.tap()
        XCTAssertTrue(clear.waitForExistence(timeout: 5), app.debugDescription)
        clear.tap()
        XCTAssertTrue(clear.waitForNonExistence(timeout: 5), app.debugDescription)
    }

    /// Pip has a chronicle sheet for a session paizo.com doesn't list yet: the adventures' title counts it, its row
    /// says so in words and with a badge, the level says it is counted, and its details say where its numbers
    /// come from.
    @MainActor
    func testAnUnreportedChronicleIsMarkedAsNotReported() {
        app.staticTexts["Pip Underbough"].firstMatch.tap()
        XCTAssertTrue(element("unreported-totals").waitForExistence(timeout: 5), app.debugDescription)
        let adventures = app.buttons["Adventures (4 · 1 not reported)"]
        scrollIntoView(adventures)
        XCTAssertTrue(adventures.waitForExistence(timeout: 5), app.debugDescription)
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Not reported yet'")).firstMatch
        scrollIntoView(row)
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(element("unreported-badge").exists, app.debugDescription)
        saveScreenshots("unreported")
        row.tap()
        XCTAssertTrue(element("unreported-banner").waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("unreported-session")
    }

    /// Pip's GM credit for The Lantern Fair, which she had already played, needs a Replay (R2.12): its row says so
    /// in words and with a badge, and its details say why and take a Replay, which can be taken off again.
    @MainActor
    func testARepeatNeedsAReplay() {
        app.staticTexts["Pip Underbough"].firstMatch.tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'needs a Replay'")).firstMatch
        scrollIntoView(row)
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(element("duplicate-badge").exists, app.debugDescription)
        saveScreenshots("duplicate")
        row.tap()
        XCTAssertTrue(element("duplicate-banner").waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(element("use-replay").label, "Mark Replay Used")
        element("use-replay").tap()
        XCTAssertTrue(element("remove-replay").waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(element("remove-replay").label, "Remove Replay")
        saveScreenshots("replay")
        // Taken off again, so the other tests see the demo as it was.
        element("remove-replay").tap()
        XCTAssertTrue(element("use-replay").waitForExistence(timeout: 5), app.debugDescription)
    }

    @MainActor
    func testTheAccountMenuOpensAbout() {
        app.buttons["Account"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Leave the Demo"].waitForExistence(timeout: 5), app.debugDescription)
        app.buttons["About Chronicle Keeper"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("about")
        // The last line of the page, which isn't there until it's scrolled to.
        let policy = app.links["Privacy Policy"].firstMatch
        for _ in 0..<5 where !(policy.exists && policy.isHittable) { app.swipeUp() }
        XCTAssertTrue(policy.isHittable, app.debugDescription)
        saveScreenshots("about-links")
    }

    /// The page is read off the screen: white text on white is still there for a test that asks for it.
    @MainActor
    func testALicenseCanBeReadInThePaintedLook() throws {
        app.buttons["Account"].firstMatch.tap()
        app.buttons["About Chronicle Keeper"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5), app.debugDescription)
        let license = app.buttons["ORC License"].firstMatch
        for _ in 0..<5 where !(license.exists && license.isHittable) { app.swipeUp() }
        license.tap()
        let text = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'ATTRIBUTION NOTICE'")).firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5), app.debugDescription)
        sleep(1)
        // Its first lines: on an iPad the text goes on below the sheet, where the page behind it would count.
        let firstLines = CGRect(origin: text.frame.origin, size: CGSize(width: text.frame.width, height: 200))
        let share = try XCUIScreen.main.screenshot().image.shareOfInk(in: firstLines)
        XCTAssertGreaterThan(share, 0.02, "the license's text can't be told from its page")
        saveScreenshots("license")
    }

    @MainActor
    func testTheFinderOffersAnAdventureNobodyHasPlayed() {
        app.buttons["Who Can Play…"].firstMatch.tap()
        let search = app.textFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), app.debugDescription)
        if UIDevice.current.userInterfaceIdiom == .pad {
            // The system's usual sheet left the field 548 points wide on a 13-inch iPad (#305).
            sleep(1)
            XCTAssertGreaterThan(search.frame.width, 600, app.debugDescription)
        }
        search.tap()
        search.typeText("Clockmaker")
        let adventure = app.staticTexts["#6-14: The Clockmaker's Debt"].firstMatch
        XCTAssertTrue(adventure.waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("finder")
        adventure.tap()
        XCTAssertTrue(app.buttons["Other Adventures"].waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("finder-candidates")
    }
}

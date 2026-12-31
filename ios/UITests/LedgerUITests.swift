import XCTest

/// The gold and purchases ledger in the demo account (R5): its lines, folding a group away, and linking a marked
/// purchase.
final class LedgerUITests: DemoAppTestCase {
    @MainActor
    func testTheLedgerShowsPurchasesAndTakesANewOne() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let ledger = app.buttons["Gold & Purchases"]
        scrollIntoView(ledger)
        XCTAssertTrue(ledger.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["Before the First Adventure"].exists, app.debugDescription)
        // VoiceOver reads an adventure's level in words too (R5.16).
        let played = app.buttons.matching(NSPredicate(format: "value CONTAINS 'Played at level 1'")).firstMatch
        XCTAssertTrue(played.exists, app.debugDescription)
        saveScreenshots("ledger-start")
        let sale = app.staticTexts["Sold: Leather Armor"]
        scrollIntoView(sale)
        XCTAssertTrue(sale.exists, app.debugDescription)
        saveScreenshots("ledger")
        let add = app.buttons["Add Purchase"].firstMatch
        scrollIntoView(add)
        add.tap()
        let name = app.textFields["purchase-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5), app.debugDescription)
        name.tap()
        name.typeText("Rope")
        saveScreenshots("purchase-editor")
        let price = app.textFields["Price of one"]
        price.tap()
        price.typeText("5 sp")
        app.steppers.firstMatch.buttons.element(boundBy: 1).tap()
        saveScreenshots("purchase-editor-filled")
        app.buttons["Add"].tap()
        XCTAssertTrue(app.staticTexts["Rope, 2 of them"].waitForExistence(timeout: 5), app.debugDescription)
    }

    /// In landscape, a 13-inch iPad with the sidebar open puts the ledger in the page's second column, too narrow
    /// for every column: a line with a field still keeps its label beside the field, for gold and for credits
    /// (#211). It bites only there: a narrower iPad (CI's) shows one wide column, where the line fits anyway.
    @MainActor
    func testALedgerLineKeepsItsLabelBesideItsFieldInLandscape() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Only an iPad's page has a second column")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        for (character, label) in [("Valeria Stonebrook", "Starting gold"), ("Zix-7", "Starting credits")] {
            app.staticTexts[character].firstMatch.tap()
            let text = app.staticTexts[label].firstMatch
            scrollIntoView(text)
            XCTAssertTrue(text.waitForExistence(timeout: 5), app.debugDescription)
            let field = app.textFields["Starting funds"].firstMatch
            XCTAssertLessThan(abs(text.frame.midY - field.frame.midY), field.frame.height / 2,
                              "\(character): label \(text.frame), field \(field.frame)")
            // Where the columns are narrowed ("Amount" over them), "Starting credits" is too long for one line: it
            // wraps (about 40 points high) instead of being cut on one (about 20) (#213).
            if label == "Starting credits", app.staticTexts["Amount"].exists {
                XCTAssertGreaterThan(text.frame.height, 30, "\(character): \(text.frame)")
            }
            saveScreenshots("ledger-one-line-\(character.prefix(3))")
            XCUIDevice.shared.orientation = .landscapeLeft
        }
    }

    /// Income earned after an adventure and not on its sheet counts in the balance (R5.14).
    @MainActor
    func testIncomeEarnedAfterAnAdventureCountsInTheBalance() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let balance = app.staticTexts["Balance: 96 gp"]
        XCTAssertTrue(balance.waitForExistence(timeout: 5), app.debugDescription)
        let field = app.textFields.matching(NSPredicate(format: "label BEGINSWITH 'Income earned after'")).firstMatch
        scrollIntoView(field)
        XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
        field.tap()
        field.typeText("10 gp\n")
        XCTAssertTrue(app.staticTexts["Balance: 106 gp"].waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("ledger-income")
    }

    /// An amount typed without Return is kept, for its own character, when another one is tapped in the sidebar; and
    /// also when the app is left, since it may be ended there (#289).
    @MainActor
    func testATypedAmountStaysWithItsCharacter() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Only an iPad has the sidebar beside the page")
        let balance = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Balance: '")).firstMatch
        app.staticTexts["Pip Underbough"].firstMatch.tap()
        XCTAssertTrue(balance.waitForExistence(timeout: 5), app.debugDescription)
        let otherBalance = balance.label

        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Balance: 96 gp"].waitForExistence(timeout: 5), app.debugDescription)
        let incomes = app.textFields.matching(NSPredicate(format: "label BEGINSWITH 'Income earned after'"))
        typeWithoutReturn("10 gp", in: incomes.element(boundBy: 0))
        app.staticTexts["Pip Underbough"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts[otherBalance].waitForExistence(timeout: 5), app.debugDescription)

        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Balance: 106 gp"].waitForExistence(timeout: 5), app.debugDescription)
        typeWithoutReturn("5 gp", in: incomes.element(boundBy: 1))
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.staticTexts["Balance: 111 gp"].waitForExistence(timeout: 5), app.debugDescription)
    }

    @MainActor
    private func typeWithoutReturn(_ text: String, in field: XCUIElement) {
        scrollIntoView(field)
        XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
        field.tap()
        field.typeText(text)
        XCTAssertEqual(field.value as? String, text)
    }

    /// Sell Inventory beside Add Purchase lists what was bought earlier and still owned; what's ticked sells in one
    /// go after that adventure (R5.15).
    @MainActor
    func testSellInventorySellsWhatsTickedAfterTheAdventure() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let sell = element("sell-inventory")
        scrollIntoView(sell)
        XCTAssertTrue(sell.waitForExistence(timeout: 5), app.debugDescription)
        sell.tap()
        let longsword = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Longsword'")).firstMatch
        XCTAssertTrue(longsword.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Leather Armor'")).firstMatch.exists,
                       "something already sold is offered again")
        longsword.tap()
        saveScreenshots("sell-inventory")
        element("sell-chosen").tap()
        let sold = app.staticTexts["Sold: Longsword"]
        scrollIntoView(sold)
        XCTAssertTrue(sold.waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("sell-inventory-sold")
    }

    @MainActor
    func testALedgerGroupFoldsAwayAndBack() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let start = app.buttons["Before the First Adventure"]
        scrollIntoView(start)
        XCTAssertTrue(start.waitForExistence(timeout: 5), app.debugDescription)
        let startingGold = app.staticTexts["Starting gold"].firstMatch
        XCTAssertTrue(startingGold.exists, app.debugDescription)
        start.tap()
        XCTAssertTrue(startingGold.waitForNonExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue((start.value as? String)?.hasPrefix("Collapsed") == true, app.debugDescription)
        saveScreenshots("ledger-folded")
        // Unfolded again: the state is kept across launches, and the other tests expect the ledger open.
        start.tap()
        XCTAssertTrue(startingGold.waitForExistence(timeout: 5), app.debugDescription)
    }

    @MainActor
    func testAMarkedPurchaseIsLinkedToAnotherCharactersBoonAndUnlinked() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let warning = app.buttons["May not be Society legal"].firstMatch
        scrollIntoView(warning)
        XCTAssertTrue(warning.waitForExistence(timeout: 5), app.debugDescription)
        warning.tap()
        let link = app.buttons["Link a Boon or Chronicle Sheet…"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("legality-warning")
        reopen(link, with: warning)
        link.tap()
        let boon = app.buttons["Lantern Fair Keepsake"].firstMatch
        XCTAssertTrue(boon.waitForExistence(timeout: 5), "Pip's boon was not offered: \(app.debugDescription)")
        saveScreenshots("link-picker")
        boon.tap()
        let check = app.buttons["Linked to a boon"].firstMatch
        XCTAssertTrue(check.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(warning.exists, app.debugDescription)
        saveScreenshots("ledger-linked")
        check.tap()
        let unlink = app.buttons["Unlink"].firstMatch
        XCTAssertTrue(unlink.waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("legality-check")
        reopen(unlink, with: check)
        unlink.tap()
        XCTAssertTrue(warning.waitForExistence(timeout: 5), app.debugDescription)
    }
}

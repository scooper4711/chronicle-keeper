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
        // Turning the device can close the popover.
        if !link.exists { warning.tap() }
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
        if !unlink.exists { check.tap() }
        unlink.tap()
        XCTAssertTrue(warning.waitForExistence(timeout: 5), app.debugDescription)
    }
}

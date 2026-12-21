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

    /// In landscape, a 13-inch iPad puts the ledger in the page's second column, narrower than all its columns: a
    /// line still keeps its label and its field on one line there (#211).
    @MainActor
    func testALedgerLineKeepsItsLabelBesideItsFieldInLandscape() {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let label = app.staticTexts["Starting gold"].firstMatch
        scrollIntoView(label)
        XCTAssertTrue(label.waitForExistence(timeout: 5), app.debugDescription)
        let field = app.textFields["Starting funds"].firstMatch
        XCTAssertTrue(field.exists, app.debugDescription)
        assertOnOneLine(label, field)
        saveScreenshots("ledger-one-line")
        XCUIDevice.shared.orientation = .landscapeLeft
        // With the sidebar closed, the column is wider: the line still keeps to one line.
        let sidebar = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sidebar'")).firstMatch
        XCTAssertTrue(sidebar.waitForExistence(timeout: 5), app.debugDescription)
        sidebar.tap()
        scrollIntoView(label)
        assertOnOneLine(label, field)
        saveScreenshots("ledger-one-line-no-sidebar")
    }

    private func assertOnOneLine(_ label: XCUIElement, _ field: XCUIElement,
                                 file: StaticString = #filePath, line: UInt = #line) {
        let section = app.buttons["Gold & Purchases"].firstMatch.frame
        XCTAssertLessThan(abs(label.frame.midY - field.frame.midY), field.frame.height / 2,
                          "label \(label.frame), field \(field.frame), section \(section)", file: file, line: line)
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

import XCTest

/// The character's page changes between one and two columns without losing what a section holds (R12.10). On a
/// 13-inch iPad, rotating crosses between them; on a narrower one both orientations stay in one column.
final class PageColumnsUITests: DemoAppTestCase {
    @MainActor
    func testATypedPurchaseSurvivesRotation() {
        XCUIDevice.shared.orientation = .portrait
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let add = app.buttons["Add Purchase"].firstMatch
        scrollIntoView(add)
        XCTAssertTrue(add.waitForExistence(timeout: 5), app.debugDescription)
        add.tap()
        let name = app.textFields["purchase-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5), app.debugDescription)
        name.tap()
        name.typeText("Rope")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        XCTAssertEqual(name.value as? String, "Rope", app.debugDescription)
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        XCTAssertEqual(name.value as? String, "Rope", app.debugDescription)
    }

    /// Turning an iPad also crosses between the adventures' columns and two lines per session, which builds the rows
    /// anew: the confirmation opened from a row, and what was typed in it, stay (R12.11).
    @MainActor
    func testACheckedSheetSurvivesRotation() {
        XCUIDevice.shared.orientation = .portrait
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let menu = app.buttons["Chronicle sheet, with warnings"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), app.debugDescription)
        scrollIntoView(menu)
        menu.tap()
        let check = app.buttons["Check What Was Read…"].firstMatch
        XCTAssertTrue(check.waitForExistence(timeout: 5), app.debugDescription)
        check.tap()
        let number = app.textFields["sheet-field-characterNumber"]
        XCTAssertTrue(number.waitForExistence(timeout: 10), app.debugDescription)
        let filled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '123456-2002'"), object: number)
        XCTAssertEqual(XCTWaiter.wait(for: [filled], timeout: 10), .completed, app.debugDescription)
        number.tap()
        number.typeText("7")
        let typed = number.value as? String
        XCTAssertNotEqual(typed, "123456-2002", app.debugDescription)
        for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
            XCUIDevice.shared.orientation = orientation
            sleep(3)
            XCTAssertTrue(number.exists, "the confirmation closed: \(app.debugDescription)")
            XCTAssertEqual(number.value as? String, typed, app.debugDescription)
        }
    }
}

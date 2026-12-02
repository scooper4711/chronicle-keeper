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
}

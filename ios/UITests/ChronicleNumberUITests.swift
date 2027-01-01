import XCTest

/// The number of a session's Chronicle (#308): counted by the app until the player types the one on the sheet.
final class ChronicleNumberUITests: DemoAppTestCase {
    /// A typed number shows in the list, what can't be a number is refused with the reason, and an emptied field
    /// goes back to counting.
    @MainActor
    func testTheNumberOnAChronicleCanBeTyped() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let row = app.buttons.matching(identifier: "session-details")
            .matching(NSPredicate(format: "label CONTAINS '#6-02'")).firstMatch
        scrollIntoView(row)
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("chronicle-number-list")
        row.tap()

        let field = app.textFields["chronicle-number"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
        let counted = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Counted by the app.'")).firstMatch
        XCTAssertTrue(counted.exists, app.debugDescription)
        saveScreenshots("chronicle-number-counted")

        type("0", in: field)
        let refused = element("chronicle-number-refused")
        XCTAssertTrue(refused.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(counted.exists, "0 was saved: \(app.debugDescription)")

        type("47", in: field)
        XCTAssertTrue(counted.waitForNonExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(refused.exists, app.debugDescription)
        saveScreenshots("chronicle-number-typed")
        goBack(from: "#6-02")
        XCTAssertTrue(number(47).waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("chronicle-number-typed-list")

        row.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
        type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2), in: field)
        XCTAssertTrue(counted.waitForExistence(timeout: 5), app.debugDescription)
    }

    /// The number in the list: in its column, or first in the line under the adventure's title.
    @MainActor
    private func number(_ number: Int) -> XCUIElement {
        let column = NSPredicate(format: "label == %@", "Chronicle number \(number)")
        let underTheTitle = NSPredicate(format: "label CONTAINS %@", "Chronicle \(number)")
        return app.descendants(matching: .any)
            .matching(NSCompoundPredicate(orPredicateWithSubpredicates: [column, underTheTitle])).firstMatch
    }

    @MainActor
    private func type(_ text: String, in field: XCUIElement) {
        field.tap()
        field.typeText(text + "\n")
    }
}

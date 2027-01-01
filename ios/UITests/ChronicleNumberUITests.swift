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

    /// Most people type and go on without Return: the number is kept when they leave the app, go back or, beside the
    /// list on an iPad, choose another character.
    @MainActor
    func testATypedNumberIsKeptWithoutReturn() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let row = app.buttons.matching(identifier: "session-details")
            .matching(NSPredicate(format: "label CONTAINS '#6-02'")).firstMatch
        let field = app.textFields["chronicle-number"].firstMatch
        let counted = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Counted by the app.'")).firstMatch
        scrollIntoView(row)
        row.tap()
        XCTAssertTrue(counted.waitForExistence(timeout: 5), app.debugDescription)
        field.tap()
        field.typeText("47")
        waitFor("47", in: field)
        XCTAssertTrue(counted.exists, "it was saved before the app was left, so this shows nothing")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(counted.waitForNonExistence(timeout: 10), "not kept on leaving: \(app.debugDescription)")

        replace(with: "48", in: field)
        goBack(from: "#6-02")
        XCTAssertTrue(number(48).waitForExistence(timeout: 5), "not kept on going back: \(app.debugDescription)")

        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        row.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
        replace(with: "49", in: field)
        app.staticTexts["Morrow Ashgrove"].firstMatch.tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), app.debugDescription)
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        scrollIntoView(row)
        XCTAssertTrue(number(49).waitForExistence(timeout: 5), "not kept in the sidebar: \(app.debugDescription)")
    }

    /// The number in the list: in its column, or first in the line under the adventure's title.
    @MainActor
    private func number(_ number: Int) -> XCUIElement {
        let column = NSPredicate(format: "label == %@", "Chronicle number \(number)")
        let underTheTitle = NSPredicate(format: "label CONTAINS %@", "Chronicle \(number)")
        return app.descendants(matching: .any)
            .matching(NSCompoundPredicate(orPredicateWithSubpredicates: [column, underTheTitle])).firstMatch
    }

    /// Types over a number of two digits, without Return.
    @MainActor
    private func replace(with text: String, in field: XCUIElement) {
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2) + text)
        waitFor(text, in: field)
    }

    /// `typeText` can return before its letters have arrived.
    @MainActor
    private func waitFor(_ text: String, in field: XCUIElement) {
        let typed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", text), object: field)
        XCTAssertEqual(XCTWaiter.wait(for: [typed], timeout: 10), .completed, app.debugDescription)
    }

    @MainActor
    private func type(_ text: String, in field: XCUIElement) {
        field.tap()
        field.typeText(text + "\n")
    }
}

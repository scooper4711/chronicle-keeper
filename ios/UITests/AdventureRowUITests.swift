import XCTest

/// An adventure's row in a character's list.
final class AdventureRowUITests: DemoAppTestCase {
    /// Valeria's Chronicle for a higher level isn't counted yet. On a phone that note stands below the facts, and
    /// leaves the date and the kind their one line (#270).
    @MainActor
    func testANoteAboutTheXPLeavesTheRowItsRoomOnAPhone() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "an iPad's table has room for it")
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let note = app.staticTexts.matching(identifier: "xp-note").firstMatch
        scrollIntoView(note)
        XCTAssertTrue(note.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(note.label, "(not counted yet)")
        // The nearest facts above the note are its own row's.
        let kinds = app.staticTexts.matching(identifier: "Scenario").allElementsBoundByIndex
        let kind = try XCTUnwrap(kinds.filter { $0.frame.minY < note.frame.minY }.max { $0.frame.minY < $1.frame.minY })
        XCTAssertGreaterThanOrEqual(note.frame.minY, kind.frame.maxY, "the note is below the facts")
        XCTAssertLessThan(kind.frame.height, 30, "\"Scenario\" is on one line")
        XCTAssertLessThan(note.frame.height, 25, "the note is on one line")
        saveScreenshots("adventure-row")
    }
}

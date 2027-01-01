import XCTest

/// The character list's sort and filter menu (R3.10), reached where each device puts it: on the iPhone's bar, in the
/// iPad's "⋯".
final class CharacterListUITests: DemoAppTestCase {
    @MainActor
    func testTheMenuSortsHidesAGameAndLimitsTheLevels() {
        choose("Name")
        XCTAssertLessThan(top("Morrow Ashgrove"), top("Valeria Stonebrook"), "sorting by name: \(app.debugDescription)")

        choose("Pathfinder Society (2nd Edition)")
        XCTAssertTrue(app.staticTexts["Valeria Stonebrook"].waitForNonExistence(timeout: 5), app.debugDescription)
        // Under the last character: on a small iPhone that is below the screen.
        let showAll = app.buttons["Show All Characters"].firstMatch
        scrollClearOfTheSearchField(showAll)
        XCTAssertTrue(app.staticTexts["Some characters are hidden."].exists, app.debugDescription)
        showAll.tap()
        for _ in 0..<5 where !app.staticTexts["Valeria Stonebrook"].exists { app.swipeDown(velocity: .slow) }
        XCTAssertTrue(app.staticTexts["Valeria Stonebrook"].waitForExistence(timeout: 5), app.debugDescription)

        // Morrow is the demo's only character above level 1 (her GM credit applied at once, R2.13); none is level 3.
        choose("From Level", "2")
        XCTAssertTrue(app.staticTexts["Valeria Stonebrook"].waitForNonExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["Morrow Ashgrove"].firstMatch.exists, app.debugDescription)
        choose("From Level", "3")
        XCTAssertTrue(app.staticTexts["No Matching Characters"].waitForExistence(timeout: 5), app.debugDescription)
        app.buttons["Show All Characters"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Valeria Stonebrook"].waitForExistence(timeout: 5), app.debugDescription)

        choose("Character Number")
        XCTAssertLessThan(
            top("Valeria Stonebrook"), top("Morrow Ashgrove"), "sorting by number: \(app.debugDescription)")
    }

    /// Opens the menu, and on the iPad the bar's "⋯" first, then taps each item in turn.
    @MainActor
    private func choose(_ items: String...) {
        let menu = app.buttons["Sort and Filter"].firstMatch
        if !menu.isHittable {
            let more = app.buttons["More"].firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 5), "no \"⋯\" on the bar: \(app.debugDescription)")
            more.tap()
        }
        XCTAssertTrue(menu.waitForExistence(timeout: 5), app.debugDescription)
        menu.tap()
        for item in items {
            let button = app.buttons[item].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5), "no \(item) in the menu: \(app.debugDescription)")
            button.tap()
        }
    }

    @MainActor
    private func top(_ name: String) -> CGFloat {
        let text = app.staticTexts[name].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 5), app.debugDescription)
        return text.frame.minY
    }
}

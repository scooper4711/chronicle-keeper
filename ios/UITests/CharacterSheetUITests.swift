import XCTest

/// The Character Sheet row (R3.3, #82): the demo's Morrow Ashgrove has a PDF, which is removed after asking, and a
/// link then takes its place.
final class CharacterSheetUITests: DemoAppTestCase {
    @MainActor
    func testAFileIsRemovedAfterAskingAndALinkTakesItsPlace() {
        app.staticTexts["Morrow Ashgrove"].firstMatch.tap()
        let file = app.staticTexts["Morrow Ashgrove.pdf"].firstMatch
        scrollIntoView(file)
        XCTAssertTrue(file.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.buttons["Open Character Sheet"].firstMatch.exists, app.debugDescription)
        saveScreenshots("character-sheet-file")

        let more = app.buttons["More for the character sheet"].firstMatch
        more.tap()
        let remove = app.buttons["Remove…"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5), app.debugDescription)
        remove.tap()
        let confirm = app.buttons["Remove"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "The removal wasn't asked: \(app.debugDescription)")
        confirm.tap()
        XCTAssertTrue(file.waitForNonExistence(timeout: 5), app.debugDescription)

        let field = app.textFields["character-sheet-link"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
        field.tap()
        field.typeText("https://pathbuilder2e.com/launch.html?build=1\n")
        app.staticTexts["Morrow Ashgrove"].firstMatch.tap()
        let site = app.staticTexts["Pathbuilder"].firstMatch
        XCTAssertTrue(site.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["Open Character Sheet"].firstMatch.exists, app.debugDescription)
        saveScreenshots("character-sheet-link")
    }
}

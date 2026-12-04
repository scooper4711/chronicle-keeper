import XCTest

/// The App Store's pictures, from the app's demo content: tabletop-kit's `store-screenshots.sh`.
/// Skipped unless the script names the folder to save into.
final class StoreScreenshots: XCTestCase {
    private var app: XCUIApplication!
    private var folder: URL!

    override func setUpWithError() throws {
        let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] ?? ""
        try XCTSkipIf(path.isEmpty, "Set SCREENSHOT_DIR to make the store screenshots.")
        folder = URL(fileURLWithPath: path)
        continueAfterFailure = false
        app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    func testCharacters() throws {
        app.launchArguments = ["-demo"]
        app.launch()
        let character = app.staticTexts["Valeria Stonebrook"].firstMatch
        XCTAssertTrue(character.waitForExistence(timeout: 30), app.debugDescription)
        try save("1-characters")
        character.tap()
        XCTAssertTrue(app.staticTexts["Reputation"].waitForExistence(timeout: 10), app.debugDescription)
        try save("2-character")
        app.swipeUp()
        try save("3-adventures")
    }

    /// The gold and purchases ledger, at a sale, so both columns of money show.
    @MainActor
    func testLedger() throws {
        try openDemoCharacter("Valeria Stonebrook")
        let sale = app.staticTexts["Sold: Leather Armor"]
        for _ in 0..<12 where !sale.exists || sale.frame.midY > app.windows.firstMatch.frame.maxY * 0.6 {
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(sale.exists, app.debugDescription)
        try save("4-ledger")
    }

    /// A Starfinder character, in the starship-metal style.
    @MainActor
    func testStarfinderCharacter() throws {
        try openDemoCharacter("Zix-7")
        try save("5-starfinder")
    }

    /// A session with its chronicle sheet, and what was read from it.
    @MainActor
    func testSessionWithItsSheet() throws {
        try openDemoCharacter("Valeria Stonebrook")
        let session = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH '#6-20: The Severed Stars'")).firstMatch
        XCTAssertTrue(session.waitForExistence(timeout: 10), app.debugDescription)
        session.tap()
        XCTAssertTrue(app.staticTexts["Chronicle Sheet"].waitForExistence(timeout: 10), app.debugDescription)
        try save("6-session")
    }

    /// Who can still play an adventure, from Warhorn's catalog of the demo.
    @MainActor
    func testWhoCanPlay() throws {
        app.launchArguments = ["-demo"]
        app.launch()
        let finder = app.buttons["Who Can Play…"].firstMatch
        XCTAssertTrue(finder.waitForExistence(timeout: 30), app.debugDescription)
        finder.tap()
        let search = app.textFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), app.debugDescription)
        search.tap()
        search.typeText("Clockmaker")
        let adventure = app.staticTexts["#6-14: The Clockmaker's Debt"].firstMatch
        XCTAssertTrue(adventure.waitForExistence(timeout: 5), app.debugDescription)
        adventure.tap()
        XCTAssertTrue(app.buttons["Other Adventures"].waitForExistence(timeout: 5), app.debugDescription)
        try save("7-who-can-play")
    }

    /// The free boons waiting to be claimed on paizo.com.
    @MainActor
    func testBoonsReadyToClaim() throws {
        try openDemoCharacter("Valeria Stonebrook")
        let ready = app.staticTexts["Ready to Claim (3)"]
        for _ in 0..<15 where !ready.exists || ready.frame.minY > app.windows.firstMatch.frame.maxY * 0.3 {
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(ready.exists, app.debugDescription)
        try save("8-boons")
    }

    private func openDemoCharacter(_ name: String) throws {
        app.launchArguments = ["-demo"]
        app.launch()
        let character = app.staticTexts[name].firstMatch
        XCTAssertTrue(character.waitForExistence(timeout: 30), app.debugDescription)
        if !character.isHittable { app.swipeUp() }
        character.tap()
        // Every character's page has its adventures; not all of them have reputation.
        let adventures = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Adventures ('")).firstMatch
        XCTAssertTrue(adventures.waitForExistence(timeout: 10), app.debugDescription)
    }

    private func save(_ name: String) throws {
        Thread.sleep(forTimeInterval: 1.5)
        let file = folder.appendingPathComponent("\(name).png")
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: file)
    }
}

import XCTest

/// At the largest accessibility text size, the status bar at the foot of the window stays a bar: its text stops
/// growing at the largest standard size and no item wraps letter by letter (#85).
final class LargeTextUITests: DemoAppTestCase {
    override var extraLaunchArguments: [String] {
        ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    }

    @MainActor
    func testTheStatusBarStaysShort() {
        let leave = app.buttons["Leave the Demo"].firstMatch
        XCTAssertTrue(leave.waitForExistence(timeout: 5), app.debugDescription)
        // Capped, the button is about 22 points tall. Uncapped it was about 52 on a 11-inch iPad, where it still fit
        // on one line, and hundreds on an iPhone, where it wrapped letter by letter.
        XCTAssertLessThan(leave.frame.height, 35, app.debugDescription)
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(leave.frame.minY, window.maxY * 0.75, "the bar rose up the screen")
        saveScreenshots("large-text")
    }

    /// Add Purchase and Sell Inventory sit side by side under an adventure: at the largest text on a small iPhone
    /// both stay whole, inside the window and apart.
    @MainActor
    func testTheLedgerButtonsFitSideBySide() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let sell = element("sell-inventory")
        scrollIntoView(sell)
        XCTAssertTrue(sell.waitForExistence(timeout: 5), app.debugDescription)
        let add = app.buttons.matching(NSPredicate(format: "label == 'Add Purchase' AND frame.minY > %f",
                                                   sell.frame.minY - 200)).firstMatch
        saveScreenshots("large-text-ledger-buttons")
        let window = app.windows.firstMatch.frame
        XCTAssertLessThanOrEqual(sell.frame.maxX, window.maxX, "Sell Inventory runs off the screen")
        XCTAssertFalse(add.frame.intersects(sell.frame), "the buttons overlap: \(app.debugDescription)")
    }
}

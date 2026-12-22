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

    /// Add Purchase and Sell Inventory sit under an adventure: at the largest text on a small iPhone they stack,
    /// each word whole, inside the window and apart.
    @MainActor
    func testTheLedgerButtonsStayWhole() {
        app.staticTexts["Valeria Stonebrook"].firstMatch.tap()
        let sell = element("sell-inventory")
        // At this size the page is long: swipe until the button is really on screen, past what `scrollIntoView` does.
        for _ in 0..<40 where !sell.exists || !sell.isHittable { app.swipeUp() }
        XCTAssertTrue(sell.isHittable, "Sell Inventory never came on screen: \(app.debugDescription)")
        saveScreenshots("large-text-ledger-buttons")
        // The Add Purchase beside this Sell Inventory: the one nearest it on the screen.
        let adds = app.buttons.matching(NSPredicate(format: "label == 'Add Purchase'")).allElementsBoundByIndex
        let add = adds.min { abs($0.frame.midY - sell.frame.midY) < abs($1.frame.midY - sell.frame.midY) }
        XCTAssertNotNil(add, app.debugDescription)
        let window = app.windows.firstMatch.frame
        XCTAssertLessThanOrEqual(sell.frame.maxX, window.maxX, "Sell Inventory runs off the screen")
        XCTAssertFalse(add?.frame.intersects(sell.frame) ?? true, "the buttons overlap: \(app.debugDescription)")
        XCTAssertGreaterThanOrEqual(sell.frame.minY, add?.frame.maxY ?? .infinity, "the buttons aren't stacked")
        // Side by side, each broke over four lines, about 300 points; stacked, each takes two whole words, about 121.
        XCTAssertLessThan(sell.frame.height, 200, "Sell Inventory breaks inside its words")
        XCTAssertLessThan(add?.frame.height ?? .infinity, 200, "Add Purchase breaks inside its words")
    }
}

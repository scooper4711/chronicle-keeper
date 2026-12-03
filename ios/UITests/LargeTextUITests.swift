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
        // One line of the bar's capped caption is about 20 points; wrapped, the button was hundreds tall.
        XCTAssertLessThan(leave.frame.height, 60, app.debugDescription)
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(leave.frame.minY, window.maxY * 0.75, "the bar rose up the screen")
        saveScreenshots("large-text")
    }
}

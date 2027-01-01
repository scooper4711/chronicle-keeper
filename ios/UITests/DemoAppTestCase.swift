import XCTest

/// Launches the app in the demo account before each test, with what the tests share: finding, scrolling to and
/// photographing what they check.
class DemoAppTestCase: XCTestCase {
    private(set) var app: XCUIApplication!
    /// Launch arguments a test case adds to `-demo`, such as a text size.
    var extraLaunchArguments: [String] { [] }
    /// What shows that the demo account is there.
    var firstText: String { "Valeria Stonebrook" }

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launchArguments = ["-demo", "-resetCharacterList"] + extraLaunchArguments
        app.launch()
        XCTAssertTrue(app.staticTexts[firstText].firstMatch.waitForExistence(timeout: 30),
                      "the demo characters did not load: \(app.debugDescription)")
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    /// An element by its identifier, whatever kind the system makes of it.
    @MainActor
    func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Scrolls until the element is well clear of the status bar at the foot of the window, which would take a tap
    /// meant for something under it. On the iPhone the adventures start below the fold, and their rows are made
    /// only as they scroll into view.
    @MainActor
    func scrollIntoView(_ element: XCUIElement) {
        let lowestMiddle = app.windows.firstMatch.frame.maxY * 0.7
        for _ in 0..<6 where !element.exists || element.frame.midY > lowestMiddle {
            app.swipeUp(velocity: .slow)
        }
    }

    /// Scrolls until the element's middle, the point a tap presses, is well above a search field at the foot of the
    /// window, as iOS puts it on an iPhone. A row can exist behind that field, and iOS itself takes no taps just above
    /// it: measured from the field's frame, 23 points above did nothing and 26 worked (iPhone SE, 3rd generation), 27
    /// and 30 (iPhone 18 Pro), both on iOS 27.2. Where the field is elsewhere, as on an iPad, the element only has to
    /// exist.
    @MainActor
    func scrollClearOfTheSearchField(_ element: XCUIElement) {
        let field = app.searchFields.firstMatch
        let window = app.windows.firstMatch.frame
        let isAtTheFoot = field.exists && field.frame.minY > window.midY
        let lowestPoint = isAtTheFoot ? field.frame.minY - 35 : .infinity
        for _ in 0..<5 where !element.exists || element.frame.midY > lowestPoint {
            app.swipeUp(velocity: .slow)
        }
    }

    /// Taps the back button of the page whose title begins with `title`: the first button of its bar. iOS 18 gives the
    /// button no identifier, its own title is whatever fits, and the order of the bars differs under an iPad's sheet.
    /// The caller checks where it landed.
    @MainActor
    func goBack(from title: String) {
        let bar = app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH %@", title)).firstMatch
        bar.buttons.firstMatch.tap()
    }

    /// Writes the screen in portrait and in landscape to SCREENSHOT_DIR, when it is set, then turns the device back
    /// to portrait, where the test goes on: a 13-inch iPad lays a page out in two columns only in landscape (#97).
    /// A turn can still close a popover, so the test opens it again (`reopen`).
    @MainActor
    func saveScreenshots(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !folder.isEmpty else { return }
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        for (orientation, label) in [(UIDeviceOrientation.portrait, "portrait"), (.landscapeLeft, "landscape")] {
            XCUIDevice.shared.orientation = orientation
            sleep(1)
            let url = URL(fileURLWithPath: folder).appendingPathComponent("\(device)-\(name)-\(label).png")
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url)
        }
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
    }

    /// Opens again what a turn of the device closed: waits for `content`, and taps `opener` once more, scrolled
    /// into view, when it doesn't come.
    @MainActor
    func reopen(_ content: XCUIElement, with opener: XCUIElement) {
        guard !content.waitForExistence(timeout: 2) else { return }
        scrollIntoView(opener)
        opener.tap()
    }
}

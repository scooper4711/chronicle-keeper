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

    /// A character's name in the list is whole, over the row's width and as many lines as it needs, not cut to a few
    /// letters beside the portrait (#246). VoiceOver says it first, although the badges are above it.
    @MainActor
    func testANameInTheListIsWhole() {
        let name = app.staticTexts["Valeria Stonebrook"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("large-text-list")
        // The name is about 490 points long on one line; two lines are about 125 high.
        let isWhole = name.frame.width > 450 || name.frame.height > 110
        XCTAssertTrue(isWhole, "the name is cut: \(name.frame) \(app.debugDescription)")
        // The row is one element for VoiceOver, so its label is in the order it is read.
        let row = NSPredicate(format: "label BEGINSWITH 'Valeria Stonebrook, ' AND label CONTAINS 'free reward'")
        XCTAssertTrue(app.descendants(matching: .any).matching(row).firstMatch.exists,
                      "the name isn't read first: \(app.debugDescription)")
    }

    /// The first name opens its character where the list starts, without scrolling: on a small iPhone only the name's
    /// first line is above the search field.
    @MainActor
    func testTheFirstNameOpensWithoutScrolling() {
        let name = app.staticTexts["Valeria Stonebrook"].firstMatch
        name.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 60, dy: 30)).tap()
        XCTAssertTrue(element("character-name").waitForExistence(timeout: 5), "not opened: \(app.debugDescription)")
    }

    /// An adventure's facts are one under the other at the largest text, each inside the window and none broken up
    /// letter by letter (#225).
    @MainActor
    func testAnAdventureIsStacked() {
        openValeria()
        let title = element("session-details")
        for _ in 0..<40 where !title.exists || !title.isHittable { app.swipeUp() }
        XCTAssertTrue(title.isHittable, "no adventure came on screen: \(app.debugDescription)")
        app.swipeUp(velocity: .slow)
        saveScreenshots("large-text-adventures")
        let window = app.windows.firstMatch.frame
        // Every row has these two; the first match of each is the first row's.
        let track = element("session-track")
        let date = element("session-date")
        for (part, fact) in [("date", date), ("track", track)] {
            XCTAssertTrue(fact.exists, "\(part) is missing: \(app.debugDescription)")
            XCTAssertGreaterThanOrEqual(fact.frame.minX, window.minX, "\(part) starts off the screen")
            XCTAssertLessThanOrEqual(fact.frame.maxX, window.maxX, "\(part) runs off the screen")
        }
        // Two lines of this text are about 122 points; broken up letter by letter, the date was many times that.
        XCTAssertLessThan(date.frame.height, 140, "the date breaks inside its words")
        // Compared sideways, since the page can still be scrolling: beside the date, the track started at its right.
        XCTAssertLessThan(track.frame.minX, date.frame.maxX, "the track is beside the date, not under it")
    }

    /// An adventure's page is no wider than the screen: the menu on it that says who played wraps its text. On a
    /// small iPhone it pushed the whole page off the left edge.
    @MainActor
    func testAnAdventuresPageFitsTheScreen() {
        let window = app.windows.firstMatch.frame
        openValeria()
        // Not every adventure's page says who played.
        let title = app.buttons.matching(identifier: "session-details")
            .matching(NSPredicate(format: "label CONTAINS '#6-05'")).firstMatch
        for _ in 0..<60 where !title.exists || !title.isHittable { app.swipeUp(velocity: .slow) }
        title.tap()
        let bar = app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH '#6-05'")).firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "another page is open: \(app.debugDescription)")
        let playedAs = element("played-as")
        XCTAssertTrue(playedAs.waitForExistence(timeout: 5), app.debugDescription)
        for _ in 0..<20 where playedAs.frame.midY > window.maxY * 0.7 { app.swipeUp(velocity: .slow) }
        saveScreenshots("large-text-session")
        XCTAssertGreaterThanOrEqual(playedAs.frame.minX, window.minX, "the page starts off the screen")
        XCTAssertLessThanOrEqual(playedAs.frame.maxX, window.maxX, "the page runs off the screen")
    }

    /// A section keeps the page's width when it is folded, so its title stays where it was (#225). Seen in Flat, as
    /// on CI, which has no painted art: there the folded adventures moved toward the middle.
    @MainActor
    func testAFoldedSectionStaysWide() {
        openValeria()
        let title = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Adventures ('")).firstMatch
        for _ in 0..<40 where !title.exists || !title.isHittable { app.swipeUp(velocity: .slow) }
        // Whether it is folded is kept across launches: start with it open, and leave it open for the other tests.
        if title.value as? String == "Collapsed" { title.tap() }
        addTeardownBlock { @MainActor in if title.exists, title.value as? String == "Collapsed" { title.tap() } }
        let adventure = element("session-details")
        XCTAssertTrue(adventure.waitForExistence(timeout: 5), app.debugDescription)
        let left = title.frame.minX
        title.tap()
        XCTAssertTrue(adventure.waitForNonExistence(timeout: 5), app.debugDescription)
        saveScreenshots("large-text-folded")
        let foldedLeft = title.frame.minX
        title.tap()
        XCTAssertTrue(adventure.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(foldedLeft, left, accuracy: 2, "the folded section moved sideways")
    }

    /// The character's name has the page's width, under the portrait, and a line of the ledger is one part under the
    /// other: what it is, its field, its balance (#236).
    @MainActor
    func testTheHeaderAndTheLedgerAreStacked() {
        openValeria()
        let portrait = app.buttons.matching(NSPredicate(format: "label ENDSWITH ' Portrait'")).firstMatch
        let name = element("character-name")
        XCTAssertTrue(name.waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("large-text-header")
        XCTAssertLessThan(name.frame.minX, portrait.frame.maxX, "the name is beside the portrait, not under it")
        // Two lines of this text are about 140 points; beside the portrait each word broke in two, over four.
        XCTAssertLessThan(name.frame.height, 180, "the name breaks inside its words")

        let field = app.textFields["Starting funds"].firstMatch
        for _ in 0..<40 where !field.exists || !field.isHittable { app.swipeUp(velocity: .slow) }
        saveScreenshots("large-text-ledger-line")
        let label = app.staticTexts["Starting gold"].firstMatch
        let balance = element("ledger-balance")
        XCTAssertLessThan(field.frame.minX, label.frame.maxX, "the field is beside its label, not under it")
        XCTAssertLessThan(balance.frame.minX, label.frame.maxX, "the balance is beside the label, not under it")
        XCTAssertLessThan(label.frame.height, 140, "the label breaks inside its words")
        let window = app.windows.firstMatch.frame
        for (part, element) in [("label", label), ("field", field), ("balance", balance)] {
            XCTAssertTrue(element.exists, "\(part) is missing: \(app.debugDescription)")
            XCTAssertLessThanOrEqual(element.frame.maxX, window.maxX, "\(part) runs off the screen")
        }
        XCTAssertFalse(app.staticTexts["Adventure or Item"].exists, "the column titles stand over no columns")
        // A line of text is as tall as any other of its size, unless the page squeezed it: an amount then shrank.
        let price = app.staticTexts["−1 gp"].firstMatch
        XCTAssertTrue(price.exists, app.debugDescription)
        XCTAssertGreaterThan(price.frame.height, 50, "the price is drawn too small")
    }

    /// Add Purchase and Sell Inventory sit under an adventure: at the largest text on a small iPhone they stack,
    /// each word whole, inside the window and apart.
    @MainActor
    func testTheLedgerButtonsStayWhole() {
        openValeria()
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

    /// The Add Purchase form stacks at the largest text on a small iPhone, so nothing of it is off the screen: the
    /// fields, a custom item's level and rarity, Cancel and Add. A purchase can be made with it from start to end
    /// (#229).
    @MainActor
    func testAPurchaseCanBeAdded() {
        openValeria()
        let open = app.buttons["Add Purchase"].firstMatch
        for _ in 0..<40 where !open.exists || !open.isHittable { app.swipeUp() }
        open.tap()
        let name = app.textFields["purchase-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5), app.debugDescription)
        name.tap()
        // A name the item data doesn't have, so the form also asks for a level and a rarity.
        name.typeText("Zzyzx")
        assertTheFormIsStackedOnTheScreen()
        let price = app.textFields["Price of one"]
        let add = app.buttons["Add"].firstMatch
        dragAboveTheKeyboard(price)
        price.tap()
        price.typeText("5 sp")
        dragAboveTheKeyboard(add)
        saveScreenshots("large-text-purchase-form")
        dragAboveTheKeyboard(add)
        add.tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5), "the form is still open: \(app.debugDescription)")
        XCTAssertTrue(app.staticTexts["Zzyzx"].waitForExistence(timeout: 5), app.debugDescription)
    }

    /// The open form's parts are one under the other, and none is past the side of the window.
    @MainActor
    private func assertTheFormIsStackedOnTheScreen() {
        let level = app.steppers.matching(NSPredicate(format: "label BEGINSWITH 'Item level'")).firstMatch
        XCTAssertTrue(level.waitForExistence(timeout: 5), app.debugDescription)
        let rarity = element("purchase-rarity")
        let (cancel, add) = (app.buttons["Cancel"].firstMatch, app.buttons["Add"].firstMatch)
        // The stacking holds on every device. CI's iPad is wide enough for the old side-by-side form, so the
        // widths below can fail only on an iPhone. Compared sideways: the page can still be scrolling after the
        // typing, so two heights read one after the other can't be compared.
        XCTAssertLessThan(add.frame.minX, cancel.frame.maxX, "Add is beside Cancel, not under it")
        XCTAssertTrue(rarity.exists, app.debugDescription)
        XCTAssertLessThan(rarity.frame.minX, level.frame.maxX, "the rarity is beside the level, not under it")
        let window = app.windows.firstMatch.frame
        for (part, control) in [("name", app.textFields["purchase-name"]), ("quantity", app.textFields["Quantity"]),
                                ("price", app.textFields["Price of one"]), ("level", level), ("rarity", rarity),
                                ("Cancel", cancel), ("Add", add)] {
            XCTAssertTrue(control.exists, "\(part) is missing: \(app.debugDescription)")
            XCTAssertGreaterThanOrEqual(control.frame.minX, window.minX, "\(part) starts off the screen")
            XCTAssertLessThanOrEqual(control.frame.maxX, window.maxX, "\(part) runs off the screen")
        }
    }

    /// Drags the page up until the element is above the status bar, which sits on the keyboard. `swipeUp` starts in
    /// the middle of the screen, where the keyboard is, and moves nothing.
    @MainActor
    private func dragAboveTheKeyboard(_ element: XCUIElement) {
        let bar = app.buttons["Leave the Demo"].firstMatch
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.45))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.25))
        for _ in 0..<15 where element.frame.maxY > bar.frame.minY {
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertLessThanOrEqual(element.frame.maxY, bar.frame.minY, "can't be reached: \(app.debugDescription)")
    }

    /// Opens the character: on a small iPhone the name starts behind the search field.
    @MainActor
    private func openValeria() {
        let name = app.staticTexts["Valeria Stonebrook"].firstMatch
        scrollClearOfTheSearchField(name)
        name.tap()
        XCTAssertTrue(element("character-name").waitForExistence(timeout: 5), "not opened: \(app.debugDescription)")
    }
}

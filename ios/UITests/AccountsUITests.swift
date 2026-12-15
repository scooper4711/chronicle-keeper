import XCTest

/// The account settings on iPad and iPhone (#160): the Accounts sheet from the Account menu, the sign-out
/// confirmation, and the sign-in form on the signed-out screen. The tests start in the demo, without an account.
final class AccountsUITests: DemoAppTestCase {
    @MainActor
    func testSigningOutOfTheDemoInTheAccountsSheetShowsTheSignInScreen() {
        app.buttons["Account"].firstMatch.tap()
        app.buttons["Accounts…"].firstMatch.tap()
        // The row reads "Signed in as, the demo account": a LabeledContent joins its label and value.
        let demo = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'the demo account'")).firstMatch
        XCTAssertTrue(demo.waitForExistence(timeout: 5), app.debugDescription)
        assertStaysOpen(demo, "the Accounts sheet")
        saveScreenshots("accounts")
        app.buttons["Sign Out…"].firstMatch.tap()
        let confirm = app.buttons["Sign Out"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), app.debugDescription)
        saveScreenshots("accounts-sign-out")
        confirm.tap()
        // Without an account of its own, the app goes back to the sign-in screen, and the sheet goes with the demo.
        XCTAssertTrue(app.buttons["Sign In…"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.buttons["Done"].waitForNonExistence(timeout: 5), app.debugDescription)
    }

    @MainActor
    func testTheSignInScreenOpensTheSignInFormAndCancelClosesIt() {
        // The status bar's Leave the Demo: with the Account menu open, a tap on the first match would only close it.
        app.buttons["Leave the Demo"].firstMatch.tap()
        let signIn = app.buttons["Sign In…"]
        XCTAssertTrue(signIn.waitForExistence(timeout: 10), app.debugDescription)
        signIn.tap()
        let title = app.staticTexts["Sign In to Paizo Organized Play"]
        XCTAssertTrue(title.waitForExistence(timeout: 5), app.debugDescription)
        assertStaysOpen(title, "the sign-in form")
        XCTAssertFalse(app.buttons["Sign In"].isEnabled, "Sign In is enabled with empty fields")
        saveScreenshots("sign-in-form")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Sign In to Paizo Organized Play"].waitForNonExistence(timeout: 5),
                      app.debugDescription)
        XCTAssertTrue(signIn.exists, app.debugDescription)
    }

    @MainActor
    func testUpdatePasswordInTheAccountsSheetStaysOpenUntilCanceled() {
        app.buttons["Account"].firstMatch.tap()
        app.buttons["Accounts…"].firstMatch.tap()
        let change = app.buttons["Update Password…"].firstMatch
        XCTAssertTrue(change.waitForExistence(timeout: 5), app.debugDescription)
        change.tap()
        let title = app.staticTexts["Sign In to Paizo Organized Play"]
        XCTAssertTrue(title.waitForExistence(timeout: 5), app.debugDescription)
        assertStaysOpen(title, "the Update Password form")
        saveScreenshots("change-password-form")
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), app.debugDescription)
        // Canceling changes nothing: the Accounts sheet is still there, on the demo account.
        XCTAssertTrue(change.waitForExistence(timeout: 5), app.debugDescription)
    }

    /// Kit 1.41.0 closed the Accounts sheet and the sign-in form by themselves about a second after they opened.
    @MainActor
    private func assertStaysOpen(_ element: XCUIElement, _ what: String) {
        XCTAssertFalse(element.waitForNonExistence(timeout: 3), "\(what) closed by itself")
    }
}

import Foundation
import OrganizedPlay

/// Which failures of a step that reads paizo.com are tried again (#156, R9.8): paizo.com often fails for a moment, and
/// a second try nearly always works. A step is a request and the reading of its answer, such as a tab read and
/// parsed, a PDF, or the sign-in.
///
/// Only failures that pass are retried: a dropped or slow connection, an HTTP 5xx, an outage page, and a page that
/// can't be read. Never a refused email address and password (trying again could lock the account), a sign-in
/// that changed, missing credentials or being offline. Chronicle Keeper only reads, so no step can have saved
/// anything on paizo.com; a step that could must never be retried, since it might then be done twice.
extension PaizoRetries {
    /// True for a failure that a later try may not meet. A sign-in paizo.com answers in a way the app can't follow
    /// (a captcha, a form leading elsewhere, a page that may say the account is locked) is never pushed against.
    static func isPassing(_ error: any Error) -> Bool {
        if case OrganizedPlayError.signInChanged = error { return false }
        if FailureMessage.isSiteChange(error) { return true }
        switch error {
        case OrganizedPlayError.http(_, let status):
            return status >= 500
        case OrganizedPlayError.signInPageMissing:
            return true
        default:
            return isPassingConnectionError(error)
        }
    }
}

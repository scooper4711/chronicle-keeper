import Foundation

/// How a step that reads paizo.com is tried again when the site stumbles (#156, R9.8): paizo.com often fails for a
/// moment, and a second try nearly always works. A step is a request and the reading of its answer, such as a tab
/// read and parsed, a PDF, or the sign-in.
///
/// Only failures that pass are retried: a dropped or slow connection, an HTTP 5xx, an outage page, and a page that
/// can't be read. Never a refused email address and password (trying again could lock the account), a sign-in
/// that changed, missing credentials or being offline. Chronicle Keeper only reads, so no step can have saved
/// anything on paizo.com; a step that could must never be retried, since it might then be done twice.
public struct RetryPolicy: Sendable {
    /// At most this many tries after the first.
    public let retries: Int
    /// The wait before the first retry; each one after waits a step longer.
    public let step: Duration
    private let sleep: @Sendable (Duration) async -> Void

    /// The suite's rule for paizo.com: at most 5 retries, after 1, 2, 3, 4 and 5 seconds.
    public static let paizo = RetryPolicy(retries: 5, step: .seconds(1))
    /// No retries, as in tests that want a failure at once.
    public static let none = RetryPolicy(retries: 0, step: .zero)

    /// `sleep` waits out the backoff; tests pass one that only records it.
    public init(
        retries: Int, step: Duration,
        sleep: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.retries = retries
        self.step = step
        self.sleep = sleep
    }

    /// The same policy with at most `retries` retries, as for the POST of a password the user just typed (#196).
    public func limited(to retries: Int) -> RetryPolicy {
        RetryPolicy(retries: min(self.retries, retries), step: step, sleep: sleep)
    }

    /// The wait before retry number `retry` (from 1).
    public func wait(before retry: Int) -> Duration {
        step * retry
    }

    /// Runs `body`, and runs it again after a wait for each failure that passes, at most `retries` more times.
    /// `onRetry` hears of each retry, with its number and its wait, before the wait.
    public func run<Value>(
        isolation: isolated (any Actor)? = #isolation,
        onRetry: (_ retry: Int, _ wait: Duration) async -> Void = { _, _ in },
        _ body: () async throws -> Value
    ) async throws -> Value {
        var retry = 0
        while true {
            do {
                return try await body()
            } catch where retry < retries && Self.isPassing(error) {
                retry += 1
                await onRetry(retry, wait(before: retry))
                await sleep(wait(before: retry))
                try Task.checkCancellation()
            }
        }
    }

    /// True for a failure that a later try may not meet. A sign-in paizo.com answers in a way the app can't follow
    /// (a captcha, a form leading elsewhere, a page that may say the account is locked) is never pushed against.
    public static func isPassing(_ error: Error) -> Bool {
        if case OrganizedPlayError.signInChanged = error { return false }
        if FailureMessage.isSiteChange(error) { return true }
        switch error {
        case OrganizedPlayError.http(_, let status):
            return status >= 500
        case OrganizedPlayError.signInPageMissing:
            return true
        case let error as URLError:
            return [.timedOut, .networkConnectionLost, .cannotConnectToHost, .badServerResponse].contains(error.code)
        default:
            return false
        }
    }
}

import Foundation

/// What the status bar says while the calls wait on paizo.com (#158).
enum CallNote {
    static let slow = "Waiting for paizo.com, which is slow to answer…"

    /// While the retry waits.
    static func retrying(_ number: Int, of retries: Int, after wait: Duration) -> String {
        let seconds = wait.components.seconds
        let after = seconds == 1 ? "1 second" : "\(seconds) seconds"
        return "paizo.com stumbled. Trying again in \(after) (\(number) of \(retries))…"
    }

    /// Once the wait is over and the retry is under way.
    static func retrying(_ number: Int, of retries: Int) -> String {
        "paizo.com stumbled. Trying again (\(number) of \(retries))…"
    }
}

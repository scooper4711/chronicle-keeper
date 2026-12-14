import Foundation
import Observation

/// Told how many requests a reading of paizo.com will make, as the reader finds out, and of each answer.
public protocol RequestTally: Sendable {
    /// More requests are coming: the reader learned of them, as a further page of sessions or a sign-in.
    func expect(_ count: Int) async
    /// An answer came back.
    func received() async
    /// What the calls are waiting on, such as a retry or a slow answer, for the status bar; nil when nothing is.
    func note(_ text: String?) async
}

extension RequestTally {
    public func note(_ text: String?) async {}
}

/// How far a refresh has read paizo.com, for its progress bar (R1.18). The number expected grows as the reader
/// learns of more pages, so the bar can step back a little when it does.
@MainActor @Observable
public final class RefreshProgress: RequestTally {
    public private(set) var expected = 0
    public private(set) var answered = 0
    /// What the calls are waiting on, so a slow paizo.com doesn't look like a hung app (#158).
    public private(set) var note: String?

    public init() {}

    /// The share answered, from 0 to 1; 0 before anything is expected.
    public var fraction: Double {
        expected > 0 ? min(1, Double(answered) / Double(expected)) : 0
    }

    public func expect(_ count: Int) {
        expected += count
    }

    public func received() {
        answered += 1
        expected = max(expected, answered)
    }

    public func note(_ text: String?) {
        note = text
    }

    /// Starts over, for a new refresh.
    public func reset() {
        expected = 0
        answered = 0
        note = nil
    }
}

import Foundation
import Observation

/// Told how many requests a reading of paizo.com will make, as the reader finds out, and of each answer.
public protocol RequestTally: Sendable {
    /// More requests are coming: the reader learned of them, as a further page of sessions or a sign-in.
    func expect(_ count: Int) async
    /// An answer came back.
    func received() async
}

/// How far a refresh has read paizo.com, for its progress bar (R1.18). The number expected grows as the reader
/// learns of more pages, so the bar can step back a little when it does.
@MainActor @Observable
public final class RefreshProgress: RequestTally {
    public private(set) var expected = 0
    public private(set) var answered = 0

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

    /// Starts over, for a new refresh.
    public func reset() {
        expected = 0
        answered = 0
    }
}

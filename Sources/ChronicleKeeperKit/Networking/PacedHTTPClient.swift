import Foundation
import OrganizedPlay

/// Sends each request through the kit's queue for paizo.com: one at a time, with a pause between one answer and the
/// next request (R9.7). paizo.com's Organized Play pages run on an old server, and a refresh, or a new user's first,
/// is many requests in a row. A request canceled before its turn is never sent, and throws `CancellationError`.
public final class PacedHTTPClient: HTTPClient {
    private let base: HTTPClient
    private let queue: PaizoQueue

    public init(_ base: HTTPClient, queue: PaizoQueue = PaizoQueue()) {
        self.base = base
        self.queue = queue
    }

    /// A fresh session of the base behind the same queue, so paizo.com still gets one call at a time.
    public func freshSession() -> HTTPClient {
        PacedHTTPClient(base.freshSession(), queue: queue)
    }

    public func forgetSession() async {
        await base.forgetSession()
    }

    public func send(_ request: URLRequest) async throws -> HTTPResponse {
        try await queue.run { try await base.send(request) }
    }
}

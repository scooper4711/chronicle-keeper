import Foundation

/// Sends one request at a time, and waits a pause between one answer and the next request (R9.7). paizo.com's
/// Organized Play pages run on an old server, and a refresh, or a new user's first, is many requests in a row.
public final class PacedHTTPClient: HTTPClient {
    /// The pause paizo.com gets between one answer and the next request.
    public static let pause: Duration = .milliseconds(500)

    private let base: HTTPClient
    private let gate: RequestGate

    /// `sleep` waits the pause out; tests pass one that only records it.
    public init(
        _ base: HTTPClient, pause: Duration = PacedHTTPClient.pause,
        sleep: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.base = base
        gate = RequestGate(pause: pause, sleep: sleep)
    }

    private init(_ base: HTTPClient, gate: RequestGate) {
        self.base = base
        self.gate = gate
    }

    /// A fresh session of the base behind the same queue, so paizo.com still gets one call at a time.
    public func freshSession() -> HTTPClient {
        PacedHTTPClient(base.freshSession(), gate: gate)
    }

    public func forgetSession() async {
        await base.forgetSession()
    }

    public func send(_ request: URLRequest) async throws -> HTTPResponse {
        await gate.enter()
        do {
            let response = try await base.send(request)
            await gate.leave()
            return response
        } catch {
            await gate.leave()
            throw error
        }
    }
}

/// Lets one request through at a time, in the order they came, each a pause after the last one finished.
actor RequestGate {
    private let pause: Duration
    private let sleep: @Sendable (Duration) async -> Void
    private let clock = ContinuousClock()
    private var isBusy = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var lastFinished: ContinuousClock.Instant?

    init(pause: Duration, sleep: @escaping @Sendable (Duration) async -> Void) {
        self.pause = pause
        self.sleep = sleep
    }

    /// Waits for the requests ahead to finish, then for what is left of the pause after the last of them.
    func enter() async {
        if isBusy {
            await withCheckedContinuation { waiting.append($0) }
        } else {
            isBusy = true
        }
        if let lastFinished {
            let left = lastFinished + pause - clock.now
            if left > .zero { await sleep(left) }
        }
    }

    /// Notes when the request finished, and lets the next one in.
    func leave() {
        lastFinished = clock.now
        if waiting.isEmpty {
            isBusy = false
        } else {
            waiting.removeFirst().resume()
        }
    }
}

import Foundation
import TablesideAccounts
import Testing
@testable import ChronicleKeeperKit

/// A step that stumbles is tried again, at most 5 times, after 1 to 5 seconds (#156, R9.8).
struct RetryPolicyTests {
    /// Records each wait instead of sleeping.
    private final class Waits: @unchecked Sendable {
        private let lock = NSLock()
        private var list: [Duration] = []
        var all: [Duration] { lock.withLock { list } }
        func add(_ wait: Duration) { lock.withLock { list.append(wait) } }
    }

    /// Counts tries, failing with `error` for the first `failures` of them.
    private final class Tries: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        var made: Int { lock.withLock { count } }
        func next(failing failures: Int, with error: Error) throws -> Int {
            let made = lock.withLock { count += 1; return count }
            if made <= failures { throw error }
            return made
        }
    }

    private static let pageChanged = ParsingError(operation: "Reading the Summary tab", reason: "no table")

    private func policy(_ waits: Waits) -> RetryPolicy {
        RetryPolicy(retries: 5, step: .seconds(1)) { waits.add($0) }
    }

    @Test func aStepThatStumblesIsTriedAgainWithLongerWaits() async throws {
        let waits = Waits()
        let tries = Tries()
        let made = try await policy(waits).run { try tries.next(failing: 2, with: Self.pageChanged) }
        #expect(made == 3)
        #expect(waits.all == [.seconds(1), .seconds(2)])
    }

    @Test func itGivesUpAfterFiveRetries() async throws {
        let waits = Waits()
        let tries = Tries()
        await #expect(throws: ParsingError.self) {
            try await policy(waits).run { try tries.next(failing: 99, with: Self.pageChanged) }
        }
        #expect(tries.made == 6)
        #expect(waits.all == [1, 2, 3, 4, 5].map { Duration.seconds($0) })
    }

    @Test(arguments: [
        OrganizedPlayError.signInRejected(paizoSays: "") as Error,
        OrganizedPlayError.signInChanged(reason: "a captcha"),
        OrganizedPlayError.noCredentials,
        URLError(.notConnectedToInternet),
        OrganizedPlayError.http(operation: "Reading the Summary tab", status: 403)
    ])
    func failuresThatWontPassAreNotRetried(error: Error) async throws {
        let waits = Waits()
        let tries = Tries()
        await #expect(throws: (any Error).self) {
            try await policy(waits).run { try tries.next(failing: 99, with: error) }
        }
        #expect(tries.made == 1)
        #expect(waits.all.isEmpty)
    }

    @Test(arguments: [
        pageChanged as Error,
        OrganizedPlayError.http(operation: "Reading the Summary tab", status: 503),
        OrganizedPlayError.signInPageMissing,
        URLError(.timedOut),
        URLError(.networkConnectionLost)
    ])
    func passingFailuresAreRetried(error: Error) {
        #expect(RetryPolicy.isPassing(error))
    }

    @Test func thePolicyForPaizoIsFiveRetriesASecondApart() {
        #expect(RetryPolicy.paizo.retries == 5)
        #expect(RetryPolicy.paizo.wait(before: 5) == .seconds(5))
        #expect(RetryPolicy.none.retries == 0)
    }

    /// The Summary tab fails once with a server error, then comes back as itself: the refresh goes through.
    @Test func aRefreshGetsPastAPageThatFailsOnce() async throws {
        let stub = try OrganizedPlayClientTests().signedInStub()
        let summary = try Fixture.text("summary")
        let tries = Tries()
        stub.on("myAccount/player") {
            let made = try tries.next(failing: 0, with: Self.pageChanged)
            return HTTPResponse(data: Data(summary.utf8), statusCode: made == 1 ? 503 : 200)
        }
        let waits = Waits()
        let client = OrganizedPlayClient(http: stub, credentials: InMemoryCredentialStore(), retry: policy(waits))
        let snapshot = try await client.fetchAccount()
        #expect(snapshot.characters.count == 9)
        #expect(tries.made == 2)
        #expect(waits.all == [.seconds(1)])
    }
}

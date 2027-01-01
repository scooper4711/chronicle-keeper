import Foundation
import struct OrganizedPlay.PaizoRetries
import TablesideAccounts
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// Which failures of a step that reads paizo.com are tried again, and which never (#156, R9.8). The kit's own tests
/// cover the waits and the number of tries.
struct PassingFailureTests {
    /// Records each wait instead of sleeping.
    private final class Waits: @unchecked Sendable {
        private let lock = NSLock()
        private var list: [Duration] = []
        var all: [Duration] { lock.withLock { list } }
        func add(_ wait: Duration) { lock.withLock { list.append(wait) } }
    }

    private static let pageChanged = ParsingError(operation: "Reading the Summary tab", reason: "no table")

    @Test(arguments: [
        OrganizedPlayError.signInRejected(paizoSays: "") as Error,
        OrganizedPlayError.signInChanged(reason: "a captcha"),
        OrganizedPlayError.noCredentials,
        URLError(.notConnectedToInternet),
        OrganizedPlayError.http(operation: "Reading the Summary tab", status: 403),
        CancellationError()
    ])
    func failuresThatWontPassAreNotRetried(error: Error) {
        #expect(!PaizoRetries.isPassing(error))
    }

    @Test(arguments: [
        pageChanged as Error,
        OrganizedPlayError.http(operation: "Reading the Summary tab", status: 503),
        OrganizedPlayError.signInPageMissing,
        URLError(.timedOut),
        URLError(.networkConnectionLost)
    ])
    func passingFailuresAreRetried(error: Error) {
        #expect(PaizoRetries.isPassing(error))
    }

    /// The Summary tab fails once with a server error, then comes back as itself: the refresh goes through.
    @Test func aRefreshGetsPastAPageThatFailsOnce() async throws {
        let stub = try OrganizedPlayClientTests().signedInStub()
        let summary = try Fixture.text("summary")
        let failures = Countdown(1)
        stub.on("myAccount/player") {
            HTTPResponse(data: Data(summary.utf8), statusCode: failures.next() ? 503 : 200)
        }
        let waits = Waits()
        let retry = PaizoRetries(retries: 5, step: .seconds(1)) { waits.add($0) }
        let client = OrganizedPlayClient(http: stub, credentials: InMemoryCredentialStore(), retry: retry)
        let snapshot = try await client.fetchAccount()
        #expect(snapshot.characters.count == 9)
        #expect(stub.sentRequests.filter { $0.url?.absoluteString.contains("myAccount/player") == true }.count == 2)
        #expect(waits.all == [.seconds(1)])
    }
}

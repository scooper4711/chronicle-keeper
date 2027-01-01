import Foundation
import struct OrganizedPlay.PaizoRetries
import TablesideAccounts
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// A password paizo.com answered is never sent again, even when the page read after it fails and the step is
/// retried (#196, R9.8): a refused password sent again and again could lock the account.
struct SignInRetryTests {
    private let account = Credentials(email: "player@example.com", password: "s3cret pass&")
    /// Five retries that don't wait.
    private let retry = PaizoRetries(retries: 5, step: .zero) { _ in /* No wait in a test. */ }

    /// The signed-in site, where paizo.com refuses the password.
    private func refusingStub() throws -> StubHTTPClient {
        let stub = try OrganizedPlayClientTests().signedInStub()
        let rejected = try Fixture.text("sign-in-rejected-ajax")
        stub.on("/ajax/", method: "POST") { HTTPResponse(data: Data(rejected.utf8)) }
        return stub
    }

    private func posts(_ stub: StubHTTPClient) -> Int {
        stub.sentRequests.filter { $0.httpMethod == "POST" }.count
    }

    @Test func aRefusedSignInWhoseCheckFailsIsSentOnce() async throws {
        let stub = try refusingStub()
        stub.on("myAccount/player") { HTTPResponse(data: Data(), statusCode: 503) }
        let store = InMemoryCredentialStore()
        let client = OrganizedPlayClient(http: stub, credentials: store, retry: retry)
        await #expect(throws: OrganizedPlayError.self) { try await client.signIn(account) }
        #expect(posts(stub) == 1)
        #expect(store.load() == nil)
    }

    @Test func anAcceptedSignInWhoseCheckFailsOnceIsSentOnceAndKept() async throws {
        let stub = try OrganizedPlayClientTests().signedInStub()
        let summary = try Fixture.text("summary")
        let failures = Countdown(1)
        stub.on("myAccount/player") {
            HTTPResponse(data: Data(summary.utf8), statusCode: failures.next() ? 503 : 200)
        }
        let store = InMemoryCredentialStore()
        let client = OrganizedPlayClient(http: stub, credentials: store, retry: retry)
        try await client.signIn(account)
        #expect(posts(stub) == 1)
        #expect(store.load() == account)
    }

    /// paizo.com may have refused a typed password before its answer was lost, so only the user sends it again.
    @Test(arguments: [URLError.Code.timedOut, .networkConnectionLost])
    func aTypedPasswordWithoutAnAnswerIsSentOnce(code: URLError.Code) async throws {
        let stub = try OrganizedPlayClientTests().signedInStub()
        stub.on("/ajax/", method: "POST") { throw URLError(code) }
        let store = InMemoryCredentialStore()
        let client = OrganizedPlayClient(http: stub, credentials: store, retry: retry)
        let failure = await #expect(throws: URLError.self) { try await client.signIn(account) }
        #expect(posts(stub) == 1)
        #expect(store.load() == nil)
        #expect(FailureMessage.text(for: try #require(failure)).hasSuffix("or try again later."))
        await #expect(throws: URLError.self) { try await client.signIn(account) }
        #expect(posts(stub) == 2)
    }

    /// A refresh with the stored password: the Summary tab asks for it, paizo.com refuses it, and the Summary tab
    /// then fails once. Reading that tab again shows the refusal, without sending the password again.
    @Test func aRefreshSendsARefusedStoredPasswordOnce() async throws {
        let stub = try refusingStub()
        let signIn = try Fixture.text("sign-in")
        // Each try is asked for the password again, and the page after it fails.
        let asks = Alternation()
        stub.on("myAccount/player") {
            asks.next() ? HTTPResponse(data: Data(signIn.utf8)) : HTTPResponse(data: Data(), statusCode: 503)
        }
        let client = OrganizedPlayClient(http: stub, credentials: InMemoryCredentialStore(account), retry: retry)
        let refusal = "That email address and password combination is not valid."
        await #expect(throws: KeptPasswordError.refused(saying: refusal)) {
            try await client.fetchAccount()
        }
        #expect(posts(stub) == 1)
    }

    /// The stored password may have been refused before the answer was lost too (#256).
    @Test func aStoredPasswordWhosePostTimesOutIsSentTwice() async throws {
        let stub = try OrganizedPlayClientTests().signedInStub()
        let signIn = try Fixture.text("sign-in")
        stub.on("myAccount/player") { HTTPResponse(data: Data(signIn.utf8)) }
        stub.on("/ajax/", method: "POST") { throw URLError(.timedOut) }
        let client = OrganizedPlayClient(http: stub, credentials: InMemoryCredentialStore(account), retry: retry)
        await #expect(throws: URLError.self) { try await client.fetchAccount() }
        #expect(posts(stub) == 2)
    }

    /// A refusal without a reason may also be a change on paizo.com, and says so (R1.6).
    @Test func aRefusalWithoutAReasonNamesBothCauses() async throws {
        let stub = try OrganizedPlayClientTests().signedInStub()
        let signIn = try Fixture.text("sign-in")
        stub.on("myAccount/player") { HTTPResponse(data: Data(signIn.utf8)) }
        stub.on("/ajax/", method: "POST") { HTTPResponse(data: Data(signIn.utf8)) }
        let client = OrganizedPlayClient(http: stub, credentials: InMemoryCredentialStore(account), retry: retry)
        await #expect(throws: OrganizedPlayError.signInRejected(paizoSays: "")) { try await client.fetchAccount() }
        #expect(posts(stub) == 1)
    }

    /// The reward lists are due, and would sign in again after the refused read (#256).
    @Test @MainActor func aRefreshThatWasRefusedReadsNothingMore() async throws {
        let repository = InMemoryCharacterRepository()
        let reader = OrganizedPlayClient(
            http: try OrganizedPlayClientTests().signedInStub(), credentials: InMemoryCredentialStore())
        try repository.saveSnapshot(try await reader.fetchAccount())
        let stub = try refusingStub()
        let signIn = try Fixture.text("sign-in")
        stub.on("myAccount/") { HTTPResponse(data: Data(signIn.utf8)) }
        let client = OrganizedPlayClient(http: stub, credentials: InMemoryCredentialStore(account), retry: retry)
        let store = CharacterStore(repository: repository) { try await client.fetchAccount() }
        store.useRewardSource(client)
        store.load()
        await store.refresh()
        await store.waitForRewards()
        let refusal = "That email address and password combination is not valid."
        #expect(store.errorMessage == "Signing in failed: “\(refusal)” Update your password under Accounts.")
        #expect(posts(stub) == 1)
    }

    @Test func aPDFSendsARefusedStoredPasswordOnce() async throws {
        let stub = try refusingStub()
        let signIn = try Fixture.text("sign-in")
        // Each try is asked for the password again, and the page after it fails.
        let asks = Alternation()
        stub.on("downloadOrgPlayCard") {
            asks.next() ? HTTPResponse(data: Data(signIn.utf8)) : HTTPResponse(data: Data(), statusCode: 503)
        }
        let client = OrganizedPlayClient(http: stub, credentials: InMemoryCredentialStore(account), retry: retry)
        let link = OrganizedPlayCardLink(
            title: "Organized Play", downloadURL: try #require(URL(string: "https://paizo.com/downloadOrgPlayCard")))
        let refusal = "That email address and password combination is not valid."
        await #expect(throws: KeptPasswordError.refused(saying: refusal)) { _ = try await client.cardPDF(from: link) }
        #expect(posts(stub) == 1)
    }
}

/// True, false, true, false…
private final class Alternation: @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0

    func next() -> Bool {
        lock.withLock {
            defer { calls += 1 }
            return calls.isMultiple(of: 2)
        }
    }
}

/// True for the first `count` calls, then false.
final class Countdown: @unchecked Sendable {
    private let lock = NSLock()
    private var left: Int

    init(_ count: Int) { left = count }

    func next() -> Bool {
        lock.withLock {
            defer { left -= 1 }
            return left > 0
        }
    }
}

import Foundation
import class OrganizedPlay.PaizoQueue
import TablesideAccounts
import TablesideShared
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// A call canceled before its turn is never sent, and the user reads no failure (R9.7). The stub cancels the task
/// that asked while it answers one page, so the next call is the one that meets the cancellation.
@MainActor
struct CanceledCallTests {
    private let account = Credentials(email: "player@example.com", password: "s3cret")

    private func session(on stub: StubHTTPClient, credentials: any CredentialStore) -> AccountSession {
        AccountSession(live: .init(
            store: credentials, settings: InMemorySettingsStorage(),
            http: PacedHTTPClient(stub, queue: PaizoQueue(pause: .zero)),
            repository: InMemoryCharacterRepository(), retry: .none))
    }

    private func sent(_ stub: StubHTTPClient, method: String = "GET") -> Int {
        stub.sentRequests.filter { $0.httpMethod == method }.count
    }

    @Test func aRefreshCanceledBetweenTwoPagesStopsWithoutAWord() async throws {
        let stub = try OrganizedPlayClientTests().signedInStub()
        try stub.cancelOnce(at: "myAccount/player", answering: "summary")
        let store = session(on: stub, credentials: InMemoryCredentialStore(account)).store
        await Task { await store.refresh() }.value
        #expect(sent(stub) == 1)
        #expect(store.errorMessage == nil)
        #expect(store.lastRefresh == nil && !store.isRefreshing)
        await store.refresh()
        #expect(store.roster.characters.count == 9)
    }

    /// The account was read by then: it stays, and only the card waits for the next refresh.
    @Test func aRefreshCanceledBeforeTheCardKeepsTheAccount() async throws {
        let stub = try OrganizedPlayClientTests().signedInStub()
        try stub.cancelOnce(at: "myAccount/rewards", answering: "boons")
        let store = session(on: stub, credentials: InMemoryCredentialStore(account)).store
        await Task { await store.refresh() }.value
        #expect(store.roster.characters.count == 9)
        #expect(!stub.sentRequests.contains { $0.url?.absoluteString.contains("downloadOrgPlayCard") == true })
        #expect(store.errorMessage == nil)
    }

    @Test func aSignInCanceledBeforeThePasswordsTurnSendsNoPassword() async throws {
        let stub = try OrganizedPlayClientTests().signedInStub()
        try stub.cancelOnce(at: "DirectAction/signIn", answering: "sign-in")
        let credentials = InMemoryCredentialStore()
        let session = session(on: stub, credentials: credentials)
        await #expect(throws: CancellationError.self) { try await Task { try await session.signIn(account) }.value }
        #expect(sent(stub, method: "POST") == 0)
        #expect(session.mode == .signedOut && !session.isSigningIn)
        #expect(credentials.load() == nil)
    }

    /// The password went out, but the page that shows whether paizo.com took it was never asked for.
    @Test func aSignInCanceledAfterThePasswordKeepsNothing() async throws {
        let stub = try OrganizedPlayClientTests().signedInStub()
        stub.cancelAfterThePassword()
        let credentials = InMemoryCredentialStore()
        let session = session(on: stub, credentials: credentials)
        await #expect(throws: CancellationError.self) { try await Task { try await session.signIn(account) }.value }
        #expect(sent(stub, method: "POST") == 1)
        #expect(session.mode == .signedOut)
        #expect(credentials.load() == nil)
    }

    /// The kept password isn't taken for refused or used up: the next refresh signs in with it.
    @Test func aRefreshCanceledDuringItsSignInCanSignInTheNextTime() async throws {
        let stub = try OrganizedPlayClientTests().signedInStub()
        try stub.askForAPasswordFirst()
        try stub.cancelOnce(at: "DirectAction/signIn", answering: "sign-in")
        let session = session(on: stub, credentials: InMemoryCredentialStore(account))
        let store = session.store
        await Task { await store.refresh() }.value
        #expect(sent(stub, method: "POST") == 0)
        #expect(store.errorMessage == nil)
        await store.refresh()
        #expect(sent(stub, method: "POST") == 1)
        #expect(store.roster.characters.count == 9)
        #expect(session.canRefresh)
    }
}

/// Outside the tests, which run on the main actor: the client asks from a thread of its own.
extension StubHTTPClient {
    /// Answers `fragment` with the fixture, and cancels the task that asked the first time.
    fileprivate func cancelOnce(at fragment: String, answering name: String) throws {
        let answer = Data(try Fixture.text(name).utf8)
        let first = Countdown(1)
        on(fragment) {
            if first.next() { withUnsafeCurrentTask { $0?.cancel() } }
            return HTTPResponse(data: answer)
        }
    }

    /// Takes the password, and cancels the task that sent it.
    fileprivate func cancelAfterThePassword() {
        on("/ajax/", method: "POST") {
            withUnsafeCurrentTask { $0?.cancel() }
            return HTTPResponse(data: Data("<html></html>".utf8))
        }
    }

    /// The Summary tab asks for a sign-in until a password was sent.
    fileprivate func askForAPasswordFirst() throws {
        let (summary, signIn) = (Data(try Fixture.text("summary").utf8), Data(try Fixture.text("sign-in").utf8))
        on("myAccount/player") { [unowned self] in
            HTTPResponse(data: sentRequests.contains { $0.httpMethod == "POST" } ? summary : signIn)
        }
    }
}

import Foundation
import struct OrganizedPlay.PaizoRetries
import TablesideAccounts
import TablesideAccountsTestSupport
import TablesideShared
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// A password paizo.com refused isn't sent again by itself, launch after launch (#256, R9.9). Each launch wires a new
/// session as the app does, over the same Keychain item, settings and files.
@MainActor
struct RefusedPasswordTests {
    private let account = Credentials(email: "player@example.com", password: "old password")
    private let settings = InMemorySettingsStorage()
    private let folder = FileManager.default.temporaryDirectory.appending(path: "refused-\(UUID().uuidString)")

    private func page(_ name: String) throws -> HTTPResponse {
        HTTPResponse(data: Data(try Fixture.text(name).utf8))
    }

    /// Every page asks for a sign-in, and the sign-in is refused, or its answer is lost.
    private func site(losesAnswer: Bool = false) throws -> StubHTTPClient {
        let site = StubHTTPClient()
        let (signIn, refused) = (try page("sign-in"), try page("sign-in-rejected-ajax"))
        site.on("https:") { signIn }
        site.on("/ajax/", method: "POST") {
            if losesAnswer { throw URLError(.timedOut) }
            return refused
        }
        return site
    }

    private func sent(_ site: StubHTTPClient) -> Int {
        site.sentRequests.filter { $0.httpMethod == "POST" }.count
    }

    private func session(_ store: any CredentialStore, on site: StubHTTPClient) -> AccountSession {
        AccountSession(live: .init(
            store: store, settings: settings, http: site, repository: FileCharacterRepository(folder: folder),
            retry: PaizoRetries(retries: 5, step: .zero) { _ in /* No wait in a test. */ }))
    }

    /// A launch, with all the app starts by itself that reads paizo.com: the boons, and for an account that was never
    /// read, the window's refresh.
    @discardableResult
    private func launch(_ store: any CredentialStore, on site: StubHTTPClient) async -> AccountSession {
        let session = session(store, on: site)
        await session.startBoons()
        if session.store.lastRefresh == nil, session.canRefresh { await session.store.refresh() }
        await settle(session)
        return session
    }

    private func settle(_ session: AccountSession) async {
        await session.store.waitForBoons()
        await session.store.waitForRewards()
    }

    /// Saves an account with boons still to download, as an earlier version of the app left it.
    private func readAccountBefore() async throws {
        let reader = OrganizedPlayClient(
            http: try OrganizedPlayClientTests().signedInStub(), credentials: InMemoryCredentialStore())
        try FileCharacterRepository(folder: folder).saveSnapshot(try await reader.fetchAccount())
    }

    @Test(arguments: [false, true])
    func aRefusedPasswordIsSentOnceInAllLaunches(wasReadBefore: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        if wasReadBefore { try await readAccountBefore() }
        let (store, site) = (DatedCredentialStore(account), try site())
        let counted: @MainActor @Sendable () -> Int = { sent(site) }
        let start: @MainActor @Sendable () async -> Void = { await launch(store, on: site) }
        let launches = await signInsPerLaunch(counted: counted, launch: start)
        #expect(launches == [1, 0, 0])
    }

    @Test func refreshDoesNotSendARefusedPasswordAndSaysWhatHelps() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let (store, site) = (DatedCredentialStore(account), try site())
        await launch(store, on: site)
        let session = await launch(store, on: site)
        for _ in 0..<2 {
            await session.refreshAsAsked()
            await settle(session)
        }
        #expect(sent(site) == 1)
        #expect(session.store.errorMessage?.contains("Update your password under Accounts") == true)
    }

    /// The app sends it twice by itself, and each Refresh once more, whatever retries it.
    @Test func aPasswordWithoutAnAnswerIsSentTwiceAndOnceForEachRefresh() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let site = try site(losesAnswer: true)
        let session = await launch(DatedCredentialStore(account), on: site)
        #expect(sent(site) == 2)
        await session.store.refresh()
        #expect(sent(site) == 2)
        for expected in [3, 4] {
            await session.refreshAsAsked()
            await settle(session)
            #expect(sent(site) == expected)
        }
    }

    @Test func signingInAnewEndsTheRefusal() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = DatedCredentialStore(account)
        await launch(store, on: try site())
        let new = Credentials(email: account.email, password: "new password")
        let session = session(store, on: try OrganizedPlayClientTests().signedInStub())
        #expect(session.live.password.isRefused)
        try await session.signIn(new)
        #expect(!session.live.password.isRefused)
        #expect(store.load() == new)
        #expect(session.store.lastRefresh == nil)
        await session.refreshAsAsked()
        await settle(session)
        #expect(session.store.lastRefresh != nil)
    }

    /// The old password's refusal arrives after the user signed in anew: it says nothing about the new one.
    @Test func aRefreshWithTheOldPasswordEndsQuietly() async throws {
        let password = KeptPassword(
            store: InMemoryCredentialStore(account), refusals: SignInRefusals(storage: settings, key: "refused"))
        let new = Credentials(email: account.email, password: "new password")
        let site = SiteWithAnEvent(base: try site()) { try await password.keep(new) }
        let client = OrganizedPlayClient(http: site, password: password)
        let store = CharacterStore(repository: InMemoryCharacterRepository()) { try await client.fetchAccount() }
        await store.refresh()
        #expect(sent(site.base) == 1)
        #expect(store.errorMessage == nil)
        #expect(!password.isRefused)
    }

    /// Four requests asked for a sign-in at once: one signs in, and the other reads its page after that.
    @Test func aRequestThatWaitedForTheSignInReadsItsPage() async throws {
        let site = SignInSite(summary: try Fixture.text("summary"), signIn: try Fixture.text("sign-in"))
        let client = OrganizedPlayClient(http: site, credentials: InMemoryCredentialStore(account))
        let endpoints = OrganizedPlayEndpoints()
        let pages = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<4 {
                group.addTask { try await client.signedInPage(endpoints.summaryPage, operation: "Reading") }
            }
            var pages: [String] = []
            for try await page in group { pages.append(page) }
            return pages
        }
        #expect(pages.count == 4 && !pages.contains(where: SignInFormParser.isSignInPage))
        #expect(await site.signIns == 1)
    }
}

/// A site where something happens while it answers a sign-in.
private struct SiteWithAnEvent: HTTPClient {
    let base: StubHTTPClient
    let event: @Sendable () async throws -> Void

    func freshSession() -> HTTPClient { self }
    func forgetSession() async { /* No cookies to drop. */ }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        if request.httpMethod == "POST" { try await event() }
        return try await base.send(request)
    }
}

/// A made-up site that asks for a sign-in until it got one, and answers that only after all four callers asked for
/// the sign-in page.
private actor SignInSite: HTTPClient {
    private let summary: String
    private let signIn: String
    private var formsOpened = 0
    private(set) var signIns = 0

    init(summary: String, signIn: String) {
        self.summary = summary
        self.signIn = signIn
    }

    nonisolated func freshSession() -> HTTPClient { self }
    func forgetSession() async { /* No cookies to drop. */ }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        if request.httpMethod == "POST" {
            while formsOpened < 4 { try await Task.sleep(for: .milliseconds(1)) }
            signIns += 1
            return HTTPResponse(data: Data("<html></html>".utf8))
        }
        if request.url?.path().contains("signIn") == true {
            formsOpened += 1
            return HTTPResponse(data: Data(signIn.utf8))
        }
        return HTTPResponse(data: Data((signIns > 0 ? summary : signIn).utf8))
    }
}

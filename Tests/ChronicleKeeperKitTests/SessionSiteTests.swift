import Foundation
import struct OrganizedPlay.PaizoRetries
import TablesideAccounts
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// paizo.com with sessions: each cookie store is signed in as somebody or nobody. A sign-in that paizo.com refuses
/// leaves the session as it was, as a real site may.
private final class SessionSite: @unchecked Sendable {
    private let lock = NSLock()
    private let passwords: [String: String]
    private var signedIn: [Int: String] = [:]
    private var nextJar = 0
    /// Accounts whose account page fails after signing in, as a check that times out.
    var failingChecks: Set<String> = []
    /// How many account-page reads fail before they work again, whoever asks.
    var checksFailingOnce = 0
    /// Who each account-page read was answered as.
    private(set) var readsAs: [String?] = []

    let summary: String
    let signInPage: String
    let page1: String
    let page2: String
    let boons: String

    init(passwords: [String: String]) throws {
        self.passwords = passwords
        summary = try Fixture.text("summary")
        signInPage = try Fixture.text("sign-in")
        page1 = try Fixture.text("sessions-page1")
        page2 = try Fixture.text("sessions-page2-ajax")
        boons = try Fixture.text("boons")
    }

    func newJar() -> Int { lock.withLock { nextJar += 1; return nextJar } }

    func forget(_ jar: Int) { lock.withLock { signedIn[jar] = nil } }

    func answer(_ request: URLRequest, jar: Int) -> HTTPResponse {
        let url = request.url?.absoluteString ?? ""
        let user = lock.withLock { signedIn[jar] }
        if request.httpMethod == "POST", url.contains("/ajax/") { return signIn(request, jar: jar) }
        // A session already signed in gets a page without the sign-in form, as paizo.com may send.
        if url.contains("DirectAction/signIn") { return page(user == nil ? signInPage : "<html>Welcome back</html>") }
        guard let user else { return page(signInPage) }
        if url.contains("myAccount/player") {
            let fails = lock.withLock { () -> Bool in
                readsAs.append(user)
                guard checksFailingOnce > 0 else { return failingChecks.contains(user) }
                checksFailingOnce -= 1
                return true
            }
            return fails ? HTTPResponse(data: Data(), statusCode: 503) : page(summary)
        }
        if url.contains("myAccount/allsessions") { return page(page1) }
        if url.contains("myAccount/rewards") { return page(boons) }
        if url.contains("/ajax/") { return page(page2) }
        return HTTPResponse(data: Data(), statusCode: 404)
    }

    private func signIn(_ request: URLRequest, jar: Int) -> HTTPResponse {
        let fields = Self.fields(of: request)
        guard let email = fields["e"], passwords[email] == fields["zzz"] else { return page(signInPage) }
        lock.withLock { signedIn[jar] = email }
        return page("<html></html>")
    }

    private func page(_ html: String) -> HTTPResponse { HTTPResponse(data: Data(html.utf8)) }

    private static func fields(of request: URLRequest) -> [String: String] {
        let body = String(bytes: request.httpBody ?? Data(), encoding: .utf8) ?? ""
        var fields: [String: String] = [:]
        for pair in body.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1).map {
                $0.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? ""
            }
            if parts.count == 2 { fields[parts[0]] = parts[1] }
        }
        return fields
    }
}

/// One cookie store on the site.
private struct SiteSession: HTTPClient {
    let site: SessionSite
    let jar: Int

    init(site: SessionSite) {
        self.site = site
        jar = site.newJar()
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse { site.answer(request, jar: jar) }
    func freshSession() -> HTTPClient { SiteSession(site: site) }
    func forgetSession() async { site.forget(jar) }
}

struct SessionSiteTests {
    private let first = Credentials(email: "player@example.com", password: "s3cret")
    private let second = Credentials(email: "other@example.com", password: "an0ther")

    private func signedInClient(
        _ site: SessionSite, credentials: InMemoryCredentialStore
    ) async throws -> OrganizedPlayClient {
        let client = OrganizedPlayClient(http: SiteSession(site: site), credentials: credentials)
        try await client.signIn(first)
        _ = try await client.fetchAccount()
        return client
    }

    @Test func aSignInWhoseCheckFailsLeavesTheWorkingSessionOnTheKeptAccount() async throws {
        let site = try SessionSite(passwords: [first.email: first.password, second.email: second.password])
        let credentials = InMemoryCredentialStore()
        let client = try await signedInClient(site, credentials: credentials)
        site.failingChecks = [second.email]
        await #expect(throws: OrganizedPlayError.self) { try await client.signIn(second) }
        #expect(credentials.load() == first)
        _ = try await client.fetchAccount()
        #expect(site.readsAs.last == first.email)
    }

    /// A try that signed in and then timed out leaves its session signed in: the next try starts in a new one.
    @Test func aRetriedSignInStartsEachTryInANewSession() async throws {
        let site = try SessionSite(passwords: [first.email: first.password])
        site.checksFailingOnce = 1
        let credentials = InMemoryCredentialStore()
        let retry = PaizoRetries(retries: 1, step: .zero) { _ in /* No wait in a test. */ }
        let client = OrganizedPlayClient(http: SiteSession(site: site), credentials: credentials, retry: retry)
        try await client.signIn(first)
        #expect(credentials.load() == first)
    }

    @Test func aWrongPasswordIsRefusedWhileTheAccountIsSignedIn() async throws {
        let site = try SessionSite(passwords: [first.email: first.password])
        let credentials = InMemoryCredentialStore()
        let client = try await signedInClient(site, credentials: credentials)
        let wrong = Credentials(email: first.email, password: "not it")
        await #expect(throws: OrganizedPlayError.self) { try await client.signIn(wrong) }
        #expect(credentials.load() == first)
    }

    @Test func aKeptSignInReadsTheNewAccountNext() async throws {
        let site = try SessionSite(passwords: [first.email: first.password, second.email: second.password])
        let credentials = InMemoryCredentialStore()
        let client = try await signedInClient(site, credentials: credentials)
        try await client.signIn(second)
        #expect(credentials.load() == second)
        _ = try await client.fetchAccount()
        #expect(site.readsAs.last == second.email)
    }

    @Test func signingOutDropsPaizosSession() async throws {
        let site = try SessionSite(passwords: [first.email: first.password])
        let credentials = InMemoryCredentialStore()
        let client = try await signedInClient(site, credentials: credentials)
        try credentials.delete()
        await client.signOut()
        await #expect(throws: OrganizedPlayError.noCredentials) { try await client.fetchAccount() }
    }
}

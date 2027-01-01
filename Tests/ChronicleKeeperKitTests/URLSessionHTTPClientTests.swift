import Foundation
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

@Suite struct URLSessionHTTPClientTests {
    @Test func configurationKeepsCookiesInMemoryAndIdentifiesTheApp() {
        let configuration = URLSessionHTTPClient.makeConfiguration()
        let agent = configuration.httpAdditionalHeaders?["User-Agent"] as? String
        #expect(agent?.hasPrefix("ChronicleKeeper/") == true)
        #expect(configuration.httpCookieAcceptPolicy == .always)
        #expect(configuration.urlCache == nil)
        #expect(configuration.requestCachePolicy == .reloadIgnoringLocalCacheData)
    }

    @Test func userAgentIsTheSuitesAndNamesNoBrowser() {
        let agent = URLSessionHTTPClient.userAgent(version: "1.4.2")
        #expect(agent == "ChronicleKeeper/1.4.2 (Tableside Toolkit; +https://www.tablesidetoolkit.com)")
    }

    @Test func aRequestNamesTheAppAndTheAnswerSaysWhereItCameFrom() async throws {
        let request = try ScriptedSite.request("/page")
        let response = try await ScriptedSite.client().send(request)
        #expect(response.statusCode == 200)
        #expect(response.finalURL == request.url)
        #expect(response.text.contains("ChronicleKeeper/"))
    }

    @Test func forgettingTheSessionDropsItsCookies() async throws {
        let client = try signedInClient()
        #expect(cookies(of: client).count == 1)
        await client.forgetSession()
        #expect(cookies(of: client).isEmpty)
    }

    /// Checking a new password must not touch the session that is signed in.
    @Test func aFreshSessionHasCookiesOfItsOwn() throws {
        let client = try signedInClient()
        let fresh = try #require(client.freshSession() as? URLSessionHTTPClient)
        #expect(cookies(of: fresh).isEmpty)
        #expect(cookies(of: client).count == 1)
    }

    /// The sign-in's form, with the password in it, isn't sent on to another site (#136).
    @Test func aFormIsNotSentOnToAnotherSite() async throws {
        let form = try ScriptedSite.request("/moved?https://other.example/page", method: "POST")
        let response = try await ScriptedSite.client().send(form)
        #expect(response.statusCode == 307)
        #expect(response.finalURL == form.url)
    }

    @Test func aFormIsSentOnWithinItsOwnSite() async throws {
        let form = try ScriptedSite.request("/moved?\(ScriptedSite.address)/page", method: "POST")
        let response = try await ScriptedSite.client().send(form)
        #expect(response.statusCode == 200)
        #expect(response.finalURL?.path() == "/page")
        #expect(response.text.hasPrefix("POST"))
    }

    /// A client with a cookie like the one paizo.com sets at sign-in. The stand-in site can't set it: a `URLProtocol`
    /// goes past the part of `URLSession` that stores cookies.
    private func signedInClient() throws -> URLSessionHTTPClient {
        let client = ScriptedSite.client()
        let cookie = try #require(HTTPCookie(properties: [
            .name: "session", .value: "signed-in", .domain: "site.example", .path: "/"
        ]))
        client.session.configuration.httpCookieStorage?.setCookie(cookie)
        return client
    }

    private func cookies(of client: URLSessionHTTPClient) -> [HTTPCookie] {
        client.session.configuration.httpCookieStorage?.cookies ?? []
    }
}

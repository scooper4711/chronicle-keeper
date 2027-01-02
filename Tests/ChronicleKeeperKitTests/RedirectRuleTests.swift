import Foundation
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// A form, such as the sign-in with the password, never follows a redirect to another site (#136).
struct RedirectRuleTests {
    private static let form = request("https://paizo.com/cgi-bin/WebObjects/Store.woa/ajax/1", method: "POST")

    @Test(arguments: [
        "https://other.example/sign-in",
        "http://paizo.com/cgi-bin/WebObjects/Store.woa/ajax/2",
        "https://paizo.com.example.net/sign-in",
        "https://store.paizo.com/sign-in"
    ])
    func aFormKeepingItsBodyStaysOnItsHost(address: String) {
        #expect(!RedirectRule.follows(from: Self.form, to: Self.request(address, method: "POST")))
    }

    @Test func aFormKeepingItsBodyFollowsOnItsOwnHost() {
        let redirect = Self.request("https://PAIZO.com/cgi-bin/WebObjects/Store.woa/ajax/2", method: "POST")
        #expect(RedirectRule.follows(from: Self.form, to: redirect))
    }

    /// A 302 or 303 turns the form into a GET without its body, as after signing in: that goes anywhere.
    @Test(arguments: ["GET", "HEAD"])
    func aRedirectWithoutTheBodyIsFollowed(method: String) {
        let redirect = Self.request("https://other.example/account", method: method)
        #expect(RedirectRule.follows(from: Self.form, to: redirect))
    }

    private static func request(_ address: String, method: String) -> URLRequest {
        var request = URLRequest(url: URL(string: address)!) // swiftlint:disable:this force_unwrapping
        request.httpMethod = method
        return request
    }
}

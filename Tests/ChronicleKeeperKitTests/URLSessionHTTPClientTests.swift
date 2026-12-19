import Foundation
import Testing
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
}

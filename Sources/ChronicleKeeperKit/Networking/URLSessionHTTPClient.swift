import Foundation

/// `HTTPClient` backed by a `URLSession` that keeps paizo.com's session cookies in memory.
public final class URLSessionHTTPClient: HTTPClient {
    private let session: URLSession

    public init(configuration: URLSessionConfiguration = URLSessionHTTPClient.makeConfiguration()) {
        session = URLSession(configuration: configuration)
    }

    /// An in-memory configuration: cookies and caches are not written to disk.
    public static func makeConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieAcceptPolicy = .always
        configuration.httpShouldSetCookies = true
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 30
        configuration.httpAdditionalHeaders = ["User-Agent": userAgent(version: appVersion)]
        return configuration
    }

    public func send(_ request: URLRequest) async throws -> HTTPResponse {
        let (data, response) = try await session.data(for: request, delegate: RedirectGuard())
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        return HTTPResponse(data: data, statusCode: status, finalURL: response.url)
    }

    /// A new ephemeral session, which has a cookie store of its own.
    public func freshSession() -> HTTPClient {
        let configuration = URLSessionHTTPClient.makeConfiguration()
        configuration.httpAdditionalHeaders = session.configuration.httpAdditionalHeaders
        configuration.timeoutIntervalForRequest = session.configuration.timeoutIntervalForRequest
        return URLSessionHTTPClient(configuration: configuration)
    }

    public func forgetSession() async {
        guard let cookies = session.configuration.httpCookieStorage else { return }
        for cookie in cookies.cookies ?? [] { cookies.deleteCookie(cookie) }
    }

    /// Safari's user agent, so paizo.com treats the app like a browser, then the app's name, version and project
    /// page, so Paizo can tell its requests apart.
    static func userAgent(version: String) -> String {
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 "
            + "Safari/605.1.15 ChronicleKeeper/\(version) (+https://github.com/scooper4711/chronicle-keeper)"
    }

    /// The running app's version; "0" where there is no app bundle, as in the unit tests.
    private static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }
}

/// Which redirects a request follows. One that keeps its body (a 307 or 308 of a form, such as the sign-in with the
/// password) is followed only over https to the host it was sent to; one that drops it (a 302 or 303, which turns a
/// form into a GET) is followed anywhere, as a browser would.
enum RedirectRule {
    static func follows(from original: URLRequest, to redirect: URLRequest) -> Bool {
        let method = redirect.httpMethod?.uppercased() ?? "GET"
        guard method != "GET", method != "HEAD" else { return true }
        guard let host = original.url?.host()?.lowercased() else { return false }
        return redirect.url?.scheme == "https" && redirect.url?.host()?.lowercased() == host
    }
}

/// Applies `RedirectRule` to each request: a redirect it refuses comes back as the 3xx response itself.
private final class RedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        guard let original = task.originalRequest else { return nil }
        return RedirectRule.follows(from: original, to: request) ? request : nil
    }
}

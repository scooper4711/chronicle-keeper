import Foundation
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// Stands in for a web site, so the real `URLSession` runs without the network. The path says how it answers:
/// `/moved?<address>` is a 307, which keeps a form's body, and any other path sends back the request's method and
/// User-Agent, a line each.
final class ScriptedSite: URLProtocol {
    static let address = "https://site.example"

    /// A client with the app's own settings that talks to this site.
    static func client() -> URLSessionHTTPClient {
        let configuration = URLSessionHTTPClient.makeConfiguration()
        configuration.protocolClasses = [ScriptedSite.self]
        return URLSessionHTTPClient(configuration: configuration)
    }

    static func request(_ path: String, method: String = "GET") throws -> URLRequest {
        guard let url = URL(string: address + path) else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.httpMethod = method
        return request
    }

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        if url.path() == "/moved" { redirect(url) } else { echo(url) }
    }

    override func stopLoading() {}

    private func redirect(_ url: URL) {
        let target = url.query() ?? ""
        guard let destination = URL(string: target), let response = HTTPURLResponse(
            url: url, statusCode: 307, httpVersion: "HTTP/1.1", headerFields: ["Location": target]) else { return }
        var next = request
        next.url = destination
        client?.urlProtocol(self, wasRedirectedTo: next, redirectResponse: response)
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }

    private func echo(_ url: URL) {
        guard let response = HTTPURLResponse(
            url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [:]) else { return }
        let lines = [request.httpMethod, request.value(forHTTPHeaderField: "User-Agent")].map { $0 ?? "none" }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(lines.joined(separator: "\n").utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

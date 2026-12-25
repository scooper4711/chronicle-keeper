import Foundation
import os
import TablesideAccounts

/// Signing in to paizo.com: with the password the user typed, or the stored one when a page asks for it.
extension OrganizedPlayClient {
    /// A page's HTML, signing in with the kept password first when paizo.com asks for it.
    func signedInPage(_ url: URL, operation: String) async throws -> String {
        let response = try await get(url, operation: operation, via: http)
        guard SignInFormParser.isSignInPage(response.text) else { return response.text }
        await tally?.expect(3)
        return try await signIn(toRead: url, operation: operation).text
    }

    /// Signs in with the kept password and returns the page that asked for it. `KeptPassword` decides whether the
    /// password may be sent, and is told what became of it. When the answer is lost it is sent at most once more, as
    /// paizo.com may have refused it already; then the step ends, whatever retries it (#256).
    func signIn(toRead url: URL, operation: String, counted: Bool = true) async throws -> HTTPResponse {
        guard password.email != nil else { throw OrganizedPlayError.noCredentials }
        // Refused earlier: paizo.com isn't even asked for its sign-in page.
        guard !password.isRefused else { throw KeptPasswordError.refused(saying: "") }
        let form = try await signInForm(counted: counted, via: http)
        let page = OSAllocatedUnfairLock<HTTPResponse?>(initialState: nil)
        do {
            try await retrying(with: retry.limited(to: 1)) {
                try await password.signIn { account in
                    let (reply, response) = try await self.submit(form(account), counted: counted, via: self.http) {
                        try await self.get(url, operation: operation, counted: counted, via: self.http)
                    }
                    page.withLock { $0 = response }
                    return try SignInReply.answer(reply: reply, accountPage: response.text)
                }
            }
        } catch KeptPasswordError.refused(saying: "") {
            // Its message also says that paizo.com's sign-in may have changed (R1.6).
            throw OrganizedPlayError.signInRejected(paizoSays: "")
        } catch where !(error is CancellationError) {
            throw UnretriedFailure(underlying: error)
        }
        if let read = page.withLock({ $0 }) { return read }
        // Another request signed in while this one waited for it.
        return try await get(url, operation: operation, counted: counted, via: http)
    }

    /// Submits the filled-in form once, then reads a page that shows whether paizo.com took it. Only the reading is
    /// retried, and its failure ends the sign-in: a retry of that would send the password again (#196).
    func submit(
        _ request: URLRequest, counted: Bool = true, via client: HTTPClient,
        thenRead read: () async throws -> HTTPResponse
    ) async throws -> (reply: String, page: HTTPResponse) {
        let reply = try await answer(to: request, counted: counted, via: client).validated(operation: "Signing in").text
        do {
            return (reply, try await retrying(read))
        } catch where !(error is CancellationError) {
            throw UnretriedFailure(underlying: error)
        }
    }

    /// Opens the sign-in page, and returns what fills in its form.
    func signInForm(
        counted: Bool = true, via client: HTTPClient
    ) async throws -> @Sendable (Credentials) -> URLRequest {
        let page = try await get(endpoints.signInPage, operation: "Opening the sign-in page", counted: counted,
                                 via: client)
        try SignInReply.checkSupported(signInPage: page.text)
        // No password field at all is an error or maintenance page, sent with an OK status during an outage.
        guard SignInFormParser.isSignInPage(page.text) else { throw OrganizedPlayError.signInPageMissing }
        let form = try SignInFormParser.form(in: page.text)
        let url = endpoints.ajaxUpdate(path: form.ajaxActionPath, containerID: form.containerID)
        // The form's address comes from the page: never send the password anywhere but paizo.com (#136).
        guard endpoints.isOnSite(url) else {
            throw OrganizedPlayError.signInChanged(reason: "the sign-in form now leads away from paizo.com")
        }
        return { URLRequest.postAjaxForm(url, fields: form.fields(for: $0)) }
    }
}

/// A failure that ends its step at once, whatever it is: `PaizoRetries.isPassing` doesn't know it, so it isn't
/// retried, and `retrying` throws what it wraps.
struct UnretriedFailure: Error {
    let underlying: Error
}

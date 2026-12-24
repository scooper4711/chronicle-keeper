import Foundation
import TablesideAccounts

/// Signing in to paizo.com: with the password the user typed, or the stored one when a page asks for it.
extension OrganizedPlayClient {
    /// A page's HTML, signing in with the stored credentials first when paizo.com asks for them.
    func signedInPage(_ url: URL, operation: String) async throws -> String {
        let response = try await get(url, operation: operation, via: http)
        guard SignInFormParser.isSignInPage(response.text) else { return response.text }
        await tally?.expect(3)
        let reply = try await submitSignIn(try storedAccount(), via: http)
        let retry = try await read(url, operation: operation, after: reply)
        try SignInReply.check(reply: reply, accountPage: retry.text)
        return retry.text
    }

    func storedAccount() throws -> Credentials {
        guard let account = credentials.load(), account.isComplete else { throw OrganizedPlayError.noCredentials }
        return account
    }

    /// Reads a page after the stored password was sent. When paizo.com answered with its sign-in form, the
    /// password may have been refused, so a failure here ends the step: a retry would send it again (#196).
    func read(
        _ url: URL, operation: String, counted: Bool = true, after reply: String
    ) async throws -> HTTPResponse {
        do {
            return try await get(url, operation: operation, counted: counted, via: http)
        } catch {
            guard !(error is CancellationError), SignInFormParser.isSignInPage(reply) else { throw error }
            throw UnretriedFailure(underlying: error)
        }
    }

    /// Submits the sign-in form with the stored password and returns paizo.com's answer. Like a password just typed,
    /// it is sent at most once more when the answer is lost, as paizo.com may have refused it already; then the step
    /// ends, since a retry of the whole step would send it again (#256).
    func submitSignIn(_ account: Credentials, counted: Bool = true, via client: HTTPClient) async throws -> String {
        let request = try await signInRequest(account, counted: counted, via: client)
        do {
            return try await retrying(with: retry.limited(to: 1)) {
                try await post(request, counted: counted, via: client)
            }
        } catch where !(error is CancellationError) {
            throw UnretriedFailure(underlying: error)
        }
    }

    /// Opens the sign-in page and fills in its form.
    func signInRequest(
        _ account: Credentials, counted: Bool = true, via client: HTTPClient
    ) async throws -> URLRequest {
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
        return URLRequest.postAjaxForm(url, fields: form.fields(for: account))
    }

    /// Sends the filled-in sign-in form and returns paizo.com's answer.
    func post(_ request: URLRequest, counted: Bool = true, via client: HTTPClient) async throws -> String {
        try await answer(to: request, counted: counted, via: client).validated(operation: "Signing in").text
    }
}

/// A failure that ends its step at once, whatever it is: `RetryPolicy` doesn't know it, so it isn't retried, and
/// `retrying` throws what it wraps.
struct UnretriedFailure: Error {
    let underlying: Error
}

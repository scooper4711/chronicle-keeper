import Foundation
import TablesideAccounts

/// Where boon PDFs come from: paizo.com, or the demo account.
public protocol BoonSource: Sendable {
    /// The boon's PDF, or nil when the site answers with a page instead, as for a boon the character can't
    /// download yet ("Must have played … to download").
    func pdf(for boon: Boon) async throws -> Data?
}

/// Signs in to paizo.com and reads the player's characters, sessions and boons, and the lists of free rewards. It
/// only ever reads.
public actor OrganizedPlayClient {
    let http: HTTPClient
    let credentials: CredentialStore
    let endpoints: OrganizedPlayEndpoints
    /// Told of each request coming and each answer, for a refresh's progress bar (R1.18).
    let tally: RequestTally?
    /// How a step is tried again when paizo.com stumbles (R9.8); the app passes `.paizo`.
    private let retry: RetryPolicy
    /// How long an answer may take before the status bar says paizo.com is slow (#158).
    private let slowAnswer: Duration
    /// A guard against a pager that never ends.
    private let maximumPages = 200

    public init(
        http: HTTPClient, credentials: CredentialStore, endpoints: OrganizedPlayEndpoints = .init(),
        tally: RequestTally? = nil, retry: RetryPolicy = .none, slowAnswer: Duration = .seconds(5)
    ) {
        self.http = http
        self.credentials = credentials
        self.endpoints = endpoints
        self.tally = tally
        self.retry = retry
        self.slowAnswer = slowAnswer
    }

    /// Signs in with new credentials and keeps them only when paizo.com accepts them. They are checked in a session
    /// of their own, so a session already signed in can't make a wrong password look right, and a failed check
    /// can't leave the working session on another account. Once kept, the working session is dropped.
    public func signIn(_ account: Credentials) async throws {
        await tally?.expect(3)
        // One session for the whole sign-in, and each request its own step: a password paizo.com answered is
        // never sent again (#196). Its POST is tried again at most once, for an answer lost on the way.
        let checking = http.freshSession()
        let request = try await retrying { try await signInRequest(account, via: checking) }
        let reply = try await retrying(with: retry.limited(to: 1)) {
            try await post(request, via: checking)
        }
        let check = try await retrying {
            try await get(endpoints.summaryPage, operation: "Checking the sign-in", via: checking)
        }
        try SignInReply.check(reply: reply, accountPage: check.text)
        // The user may have canceled the sign-in while paizo.com answered: then nothing is kept.
        try Task.checkCancellation()
        try credentials.save(account)
        await http.forgetSession()
    }

    /// Drops paizo.com's session, after the password was forgotten (#143).
    public func signOut() async { await http.forgetSession() }

    public func fetchAccount() async throws -> AccountSnapshot {
        // The Summary tab, the Sessions tab's first page and the Boons tab; more pages and a sign-in as they come.
        await tally?.expect(3)
        let (characters, card) = try await retrying {
            let summary = try await signedInPage(endpoints.summaryPage, operation: "Reading the Summary tab")
            return (try SummaryPageParser.characters(in: summary),
                    try SummaryPageParser.cardLink(in: summary, base: endpoints.base))
        }
        // The Sessions tab's pages chain, so a failure anywhere reads them again from the first.
        let sessions = try await retrying { try await allSessions() }
        let boons = try await retrying {
            let boonsPage = try await signedInPage(endpoints.boonsPage, operation: "Reading the Boons tab")
            return try BoonsPageParser.boons(in: boonsPage, base: endpoints.base)
        }
        var snapshot = AccountSnapshot(characters: characters, sessions: sessions, boons: boons, fetchedAt: Date())
        snapshot.card = card
        return snapshot
    }

    // MARK: - Boons

    /// Downloads a boon's PDF, signing in first when paizo.com asks for it.
    /// Boons download after the refresh, with their own count (R1.7), so the refresh's bar doesn't count them.
    public func pdf(for boon: Boon) async throws -> Data? {
        try await retrying {
            try await signedInPDF(boon.downloadURL, operation: "Downloading the boon \(boon.name)", counted: false)
        }
    }

    // MARK: - ID card

    /// Downloads the player's Organized Play ID card, signing in first when paizo.com asks for it.
    public func cardPDF(from link: OrganizedPlayCardLink) async throws -> Data? {
        await tally?.expect(1)
        return try await retrying {
            try await signedInPDF(link.downloadURL, operation: "Downloading your \(link.title) card")
        }
    }

    /// A PDF, signing in first when paizo.com asks for it; nil when the site answers with a page instead.
    /// `counted` says whether the refresh's progress bar counts its requests.
    private func signedInPDF(_ url: URL, operation: String, counted: Bool = true) async throws -> Data? {
        let response = try await get(url, operation: operation, counted: counted, via: http)
        guard !Self.isPDF(response.data), SignInFormParser.isSignInPage(response.text) else {
            return Self.isPDF(response.data) ? response.data : nil
        }
        if counted { await tally?.expect(3) }
        let reply = try await submitSignIn(try storedAccount(), counted: counted, via: http)
        let retry = try await read(url, operation: operation, counted: counted, after: reply)
        if Self.isPDF(retry.data) { return retry.data }
        try SignInReply.check(reply: reply, accountPage: retry.text)
        return nil
    }

    static func isPDF(_ data: Data) -> Bool {
        data.starts(with: Data("%PDF".utf8))
    }

    // MARK: - Reward lists

    /// Opens each list of free rewards on the Boons tab, as the page's own "click to expand" does, and reads it.
    /// Nothing is chosen or bought: each is a request for the list.
    public func rewardCatalog() async throws -> RewardCatalog {
        await tally?.expect(1)
        let lists = try await retrying {
            let page = try await signedInPage(endpoints.boonsPage, operation: "Reading the Boons tab")
            return try RewardListParser.links(in: page)
        }
        var offers: [RewardOffer] = []
        await tally?.expect(lists.count)
        for list in lists {
            let url = endpoints.ajaxUpdate(path: list.link.path, containerID: list.link.containerID)
            offers += try await retrying {
                let response = try await get(url, operation: "Reading the list of \(list.title)", ajax: true, via: http)
                return try RewardListParser.offers(in: response.text, list: list.title)
            }
        }
        return RewardCatalog(offers: offers, fetchedAt: Date())
    }

    // MARK: - Sessions

    private func allSessions() async throws -> [PlayedSession] {
        let first = try await signedInPage(endpoints.sessionsPage, operation: "Reading the Sessions tab")
        var page = try SessionsPageParser.page(from: first)
        var sessions = page.sessions
        var cardGameRows = page.cardGameRows
        let expectedTotal = page.range?.total
        var pagesRead = 1
        var pagesExpected = 1 + Self.pagesAfter(page.range, maximum: maximumPages - 1)
        await tally?.expect(pagesExpected - 1)
        while let next = page.nextPage, page.range?.isLastPage == false, pagesRead < maximumPages {
            if pagesRead >= pagesExpected {
                pagesExpected += 1
                await tally?.expect(1)
            }
            let url = endpoints.ajaxUpdate(path: next.path, containerID: next.containerID)
            let operation = "Reading page \(pagesRead + 1) of the Sessions tab"
            let response = try await get(url, operation: operation, ajax: true, via: http)
            page = try SessionsPageParser.page(from: response.text)
            sessions += page.sessions
            cardGameRows += page.cardGameRows
            pagesRead += 1
        }
        try checkComplete(read: sessions.count + cardGameRows, total: expectedTotal)
        return sessions
    }

    /// How many pages follow the one read, by its range ("1 to 50 of 77"), at most `maximum`.
    static func pagesAfter(_ range: PageRange?, maximum: Int) -> Int {
        guard let range, range.last < range.total else { return 0 }
        let size = max(1, range.last - range.first + 1)
        return min(maximum, (range.total - range.last + size - 1) / size)
    }

    /// `read` counts the card game's sessions too, which the page's total includes (#205).
    private func checkComplete(read: Int, total: Int?) throws {
        guard let total, read != total else { return }
        throw OrganizedPlayError.incompletePaging(read: read, total: total)
    }

    func get(
        _ url: URL, operation: String, ajax: Bool = false, counted: Bool = true, via client: HTTPClient
    ) async throws -> HTTPResponse {
        let request = ajax ? URLRequest.ajaxGet(url) : URLRequest(url: url)
        return try await answer(to: request, counted: counted, via: client).validated(operation: operation)
    }

    /// paizo.com's answer, counted for the progress bar whatever its status, unless it isn't to be. An answer that
    /// takes longer than `slowAnswer` is noted in the status bar while it is awaited.
    func answer(to request: URLRequest, counted: Bool, via client: HTTPClient) async throws -> HTTPResponse {
        let watch = Task { [tally, slowAnswer] in
            try? await Task.sleep(for: slowAnswer)
            guard !Task.isCancelled else { return false }
            await tally?.note(CallNote.slow)
            return true
        }
        let response: HTTPResponse
        do {
            response = try await client.send(request)
        } catch {
            await settle(watch)
            throw error
        }
        await settle(watch)
        if counted { await tally?.received() }
        return response
    }

    /// Stops watching for a slow answer, and takes back its note if it gave one.
    private func settle(_ watch: Task<Bool, Never>) async {
        watch.cancel()
        if await watch.value { await tally?.note(nil) }
    }

    /// A step run through the retry policy, with the status bar told while it waits to try again, and then that
    /// it is trying again.
    private func retrying<Value>(_ body: () async throws -> Value) async throws -> Value {
        try await retrying(with: retry, body)
    }

    private func retrying<Value>(with policy: RetryPolicy, _ body: () async throws -> Value) async throws -> Value {
        var retried = 0
        do {
            let value = try await policy.run(onRetry: { number, wait in
                retried = number
                await tally?.note(CallNote.retrying(number, of: policy.retries, after: wait))
            }, {
                if retried > 0 { await tally?.note(CallNote.retrying(retried, of: policy.retries)) }
                return try await body()
            })
            if retried > 0 { await tally?.note(nil) }
            return value
        } catch {
            if retried > 0 { await tally?.note(nil) }
            throw (error as? UnretriedFailure)?.underlying ?? error
        }
    }
}

extension OrganizedPlayClient: BoonSource, RewardCatalogSource, OrganizedPlayCardSource {}

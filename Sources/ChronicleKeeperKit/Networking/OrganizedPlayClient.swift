import Foundation

/// Everything the app reads from My Organized Play in one refresh.
public struct AccountSnapshot: Codable, Sendable {
    public let characters: [CharacterSummary]
    public let sessions: [PlayedSession]
    public let boons: [Boon]
    public let fetchedAt: Date
    /// The Summary tab's button for the player's ID card; nil in a snapshot saved before the app read it.
    public var card: OrganizedPlayCardLink?
    /// Where each adventure's cover is, by `AdventureEntry.id`. Not from paizo.com: `CoverFinder` looks them up
    /// once the account is read, and a refresh carries them over.
    public var covers: [String: URL] = [:]

    public init(characters: [CharacterSummary], sessions: [PlayedSession], boons: [Boon] = [], fetchedAt: Date) {
        self.characters = characters
        self.sessions = sessions
        self.boons = boons
        self.fetchedAt = fetchedAt
    }

    private enum CodingKeys: String, CodingKey { case characters, sessions, boons, fetchedAt, card, covers }

    /// Reads a snapshot saved before the app read boons or looked up covers as having none.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            characters: try values.decode([CharacterSummary].self, forKey: .characters),
            sessions: try values.decode([PlayedSession].self, forKey: .sessions),
            boons: try values.decodeIfPresent([Boon].self, forKey: .boons) ?? [],
            fetchedAt: try values.decode(Date.self, forKey: .fetchedAt))
        card = try values.decodeIfPresent(OrganizedPlayCardLink.self, forKey: .card)
        covers = try values.decodeIfPresent([String: URL].self, forKey: .covers) ?? [:]
    }
}

/// Where boon PDFs come from: paizo.com, or the demo account.
public protocol BoonSource: Sendable {
    /// The boon's PDF, or nil when the site answers with a page instead, as for a boon the character can't
    /// download yet ("Must have played … to download").
    func pdf(for boon: Boon) async throws -> Data?
}

/// Signs in to paizo.com and reads the player's characters, sessions and boons, and the lists of free rewards. It
/// only ever reads.
public actor OrganizedPlayClient {
    private let http: HTTPClient
    private let credentials: CredentialStore
    private let endpoints: OrganizedPlayEndpoints
    /// Told of each request coming and each answer, for a refresh's progress bar (R1.18).
    private let tally: RequestTally?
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

    /// Signs in with new credentials and keeps them only when paizo.com accepts them.
    public func signIn(_ account: Credentials) async throws {
        await tally?.expect(3)
        try await retrying {
            let reply = try await submitSignIn(account)
            let check = try await get(endpoints.summaryPage, operation: "Checking the sign-in")
            try SignInReply.check(reply: reply, accountPage: check.text)
        }
        try credentials.save(account)
    }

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
        let response = try await get(url, operation: operation, counted: counted)
        guard !Self.isPDF(response.data), SignInFormParser.isSignInPage(response.text) else {
            return Self.isPDF(response.data) ? response.data : nil
        }
        if counted { await tally?.expect(3) }
        let reply = try await submitSignIn(try storedAccount(), counted: counted)
        let retry = try await get(url, operation: operation, counted: counted)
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
                let response = try await get(url, operation: "Reading the list of \(list.title)", ajax: true)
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
            let response = try await get(url, operation: operation, ajax: true)
            page = try SessionsPageParser.page(from: response.text)
            sessions += page.sessions
            pagesRead += 1
        }
        try checkComplete(sessions, total: expectedTotal)
        return sessions
    }

    /// How many pages follow the one read, by its range ("1 to 50 of 77"), at most `maximum`.
    static func pagesAfter(_ range: PageRange?, maximum: Int) -> Int {
        guard let range, range.last < range.total else { return 0 }
        let size = max(1, range.last - range.first + 1)
        return min(maximum, (range.total - range.last + size - 1) / size)
    }

    private func checkComplete(_ sessions: [PlayedSession], total: Int?) throws {
        guard let total, sessions.count != total else { return }
        throw OrganizedPlayError.incompletePaging(read: sessions.count, total: total)
    }

    // MARK: - Signing in

    /// A page's HTML, signing in with the stored credentials first when paizo.com asks for them.
    private func signedInPage(_ url: URL, operation: String) async throws -> String {
        let response = try await get(url, operation: operation)
        guard SignInFormParser.isSignInPage(response.text) else { return response.text }
        await tally?.expect(3)
        let reply = try await submitSignIn(try storedAccount())
        let retry = try await get(url, operation: operation)
        try SignInReply.check(reply: reply, accountPage: retry.text)
        return retry.text
    }

    private func storedAccount() throws -> Credentials {
        guard let account = credentials.load(), account.isComplete else { throw OrganizedPlayError.noCredentials }
        return account
    }

    /// Submits the sign-in form and returns paizo.com's answer.
    private func submitSignIn(_ account: Credentials, counted: Bool = true) async throws -> String {
        let page = try await get(endpoints.signInPage, operation: "Opening the sign-in page", counted: counted)
        try SignInReply.checkSupported(signInPage: page.text)
        // No password field at all is an error or maintenance page, sent with an OK status during an outage.
        guard SignInFormParser.isSignInPage(page.text) else { throw OrganizedPlayError.signInPageMissing }
        let form = try SignInFormParser.form(in: page.text)
        let url = endpoints.ajaxUpdate(path: form.ajaxActionPath, containerID: form.containerID)
        // The form's address comes from the page: never send the password anywhere but paizo.com (#136).
        guard endpoints.isOnSite(url) else {
            throw OrganizedPlayError.signInChanged(reason: "the sign-in form now leads away from paizo.com")
        }
        let request = URLRequest.postAjaxForm(url, fields: form.fields(for: account))
        return try await answer(to: request, counted: counted).validated(operation: "Signing in").text
    }

    private func get(
        _ url: URL, operation: String, ajax: Bool = false, counted: Bool = true
    ) async throws -> HTTPResponse {
        let request = ajax ? URLRequest.ajaxGet(url) : URLRequest(url: url)
        return try await answer(to: request, counted: counted).validated(operation: operation)
    }

    /// paizo.com's answer, counted for the progress bar whatever its status, unless it isn't to be. An answer that
    /// takes longer than `slowAnswer` is noted in the status bar while it is awaited.
    private func answer(to request: URLRequest, counted: Bool) async throws -> HTTPResponse {
        let watch = Task { [tally, slowAnswer] in
            try? await Task.sleep(for: slowAnswer)
            guard !Task.isCancelled else { return false }
            await tally?.note(CallNote.slow)
            return true
        }
        let response: HTTPResponse
        do {
            response = try await http.send(request)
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

    /// A step run through the retry policy, with the status bar told while it waits to try again.
    private func retrying<Value>(_ body: () async throws -> Value) async throws -> Value {
        var retried = false
        do {
            let value = try await retry.run(onRetry: { number, wait in
                retried = true
                await tally?.note(CallNote.retrying(number, of: retry.retries, after: wait))
            }, body)
            if retried { await tally?.note(nil) }
            return value
        } catch {
            if retried { await tally?.note(nil) }
            throw error
        }
    }
}

extension OrganizedPlayClient: BoonSource, RewardCatalogSource, OrganizedPlayCardSource {}

/// What the status bar says while the calls wait on paizo.com (#158).
enum CallNote {
    static let slow = "Waiting for paizo.com, which is slow to answer…"

    static func retrying(_ number: Int, of retries: Int, after wait: Duration) -> String {
        let seconds = wait.components.seconds
        let after = seconds == 1 ? "1 second" : "\(seconds) seconds"
        return "paizo.com stumbled. Trying again in \(after) (\(number) of \(retries))…"
    }
}

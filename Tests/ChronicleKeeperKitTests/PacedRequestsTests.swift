import Foundation
import class OrganizedPlay.PaizoQueue
import TablesideAccounts
import TablesideShared
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// Answers after a short wait, failing when asked to, and notes how many requests were ever under way at once.
private final class SlowHTTPClient: HTTPClient, @unchecked Sendable {
    private let lock = NSLock()
    private var running = 0
    private(set) var mostAtOnce = 0
    private(set) var order: [String] = []
    let failing: Set<String>

    init(failing: Set<String> = []) {
        self.failing = failing
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        let name = request.url?.lastPathComponent ?? ""
        lock.withLock {
            running += 1
            mostAtOnce = max(mostAtOnce, running)
            order.append(name)
        }
        try? await Task.sleep(for: .milliseconds(20))
        lock.withLock { running -= 1 }
        if failing.contains(name) { throw URLError(.timedOut) }
        return HTTPResponse(data: Data(name.utf8))
    }

    var snapshot: (mostAtOnce: Int, order: [String]) { lock.withLock { (mostAtOnce, order) } }
}

/// Notes each pause asked for, without waiting it out.
private final class PauseRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var pauses: [Duration] = []

    var sleep: @Sendable (Duration) async -> Void {
        { [self] pause in lock.withLock { pauses.append(pause) } }
    }

    var recorded: [Duration] { lock.withLock { pauses } }

    /// A queue whose pauses are only noted. Its clock stands still, so a busy Mac can't use a pause up.
    var queue: PaizoQueue { PaizoQueue(now: { [start = ContinuousClock.now] in start }, sleep: sleep) }
}

private func request(_ name: String) -> URLRequest {
    URLRequest(url: URL(fileURLWithPath: "/\(name)"))
}

struct PacedHTTPClientTests {
    @Test func theFirstRequestGoesAtOnceAndTheNextWaitsThePause() async throws {
        let pauses = PauseRecorder()
        let client = PacedHTTPClient(SlowHTTPClient(), queue: pauses.queue)
        _ = try await client.send(request("a"))
        #expect(pauses.recorded.isEmpty)
        _ = try await client.send(request("b"))
        #expect(pauses.recorded == [.milliseconds(500)])
    }

    /// A fresh session, as for checking a new password, waits in the same queue as the working one.
    @Test func aFreshSessionGoesOneAtATimeWithTheWorkingOne() async throws {
        let base = SlowHTTPClient()
        let client = PacedHTTPClient(base, queue: PaizoQueue(pause: .zero))
        let checking = client.freshSession()
        async let first = client.send(request("a"))
        async let second = checking.send(request("b"))
        async let third = client.send(request("c"))
        _ = try await (first, second, third)
        #expect(base.snapshot.mostAtOnce == 1)
        #expect(base.snapshot.order.count == 3)
    }

    @Test func requestsAskedForAtOnceGoOneAtATime() async throws {
        let base = SlowHTTPClient()
        let client = PacedHTTPClient(base, queue: PaizoQueue(pause: .zero))
        async let first = client.send(request("a"))
        async let second = client.send(request("b"))
        async let third = client.send(request("c"))
        _ = try await (first, second, third)
        #expect(base.snapshot.mostAtOnce == 1)
        #expect(base.snapshot.order.count == 3)
    }

    @Test func aFailedRequestStillLetsTheNextOneThrough() async throws {
        let pauses = PauseRecorder()
        let client = PacedHTTPClient(SlowHTTPClient(failing: ["a"]), queue: pauses.queue)
        await #expect(throws: URLError.self) { try await client.send(request("a")) }
        #expect(try await client.send(request("b")).text == "b")
        #expect(pauses.recorded == [.milliseconds(500)])
    }
}

@MainActor
struct RefreshProgressTests {
    @Test func theShareAnsweredGrowsWithEachAnswer() {
        let progress = RefreshProgress()
        #expect(progress.fraction == 0)
        progress.expect(4)
        progress.received()
        #expect(progress.fraction == 0.25)
        progress.expect(4)
        progress.received()
        #expect(progress.fraction == 0.25)
    }

    @Test func moreAnswersThanExpectedFillTheBarAndNoMore() {
        let progress = RefreshProgress()
        progress.expect(1)
        progress.received()
        progress.received()
        #expect(progress.expected == 2)
        #expect(progress.fraction == 1)
    }

    @Test func aResetStartsOver() {
        let progress = RefreshProgress()
        progress.expect(3)
        progress.received()
        progress.reset()
        #expect(progress.expected == 0 && progress.answered == 0)
    }
}

@MainActor
struct RefreshProgressCountTests {
    private let account = Credentials(email: "player@example.com", password: "s3cret")

    /// paizo.com with the fixtures' account (77 sessions on 2 pages); `asksForPassword` makes the Summary tab ask
    /// for a sign-in first.
    private func stub(asksForPassword: Bool = false) throws -> StubHTTPClient {
        let stub = StubHTTPClient()
        let summary = try Fixture.text("summary")
        let signIn = try Fixture.text("sign-in")
        let page1 = try Fixture.text("sessions-page1")
        let page2 = try Fixture.text("sessions-page2-ajax")
        let boons = try Fixture.text("boons")
        var asked = !asksForPassword
        stub.on("myAccount/player") {
            defer { asked = true }
            return HTTPResponse(data: Data((asked ? summary : signIn).utf8))
        }
        stub.on("myAccount/allsessions") { HTTPResponse(data: Data(page1.utf8)) }
        stub.on("myAccount/rewards") { HTTPResponse(data: Data(boons.utf8)) }
        stub.on("/ajax/") { HTTPResponse(data: Data(page2.utf8)) }
        stub.on("DirectAction/signIn") { HTTPResponse(data: Data(signIn.utf8)) }
        stub.on("/ajax/", method: "POST") { HTTPResponse(data: Data("<html></html>".utf8)) }
        return stub
    }

    @Test func readingTheAccountExpectsEachPageAndCountsEachAnswer() async throws {
        let stub = try stub()
        let progress = RefreshProgress()
        let client = OrganizedPlayClient(http: stub, credentials: InMemoryCredentialStore(), tally: progress)
        _ = try await client.fetchAccount()
        #expect(progress.answered == stub.sentRequests.count)
        #expect(progress.expected == 4)
    }

    @Test func aSignInOnTheWayIsExpectedToo() async throws {
        let stub = try stub(asksForPassword: true)
        let progress = RefreshProgress()
        let client = OrganizedPlayClient(http: stub, credentials: InMemoryCredentialStore(account), tally: progress)
        _ = try await client.fetchAccount()
        #expect(progress.answered == stub.sentRequests.count)
        #expect(progress.expected == 7)
    }

    @Test func theCardAndABoonAreEachExpected() async throws {
        let stub = try stub()
        stub.on("downloadOrgPlayCard") { HTTPResponse(data: Data("%PDF card".utf8)) }
        let progress = RefreshProgress()
        let client = OrganizedPlayClient(http: stub, credentials: InMemoryCredentialStore(), tally: progress)
        let link = OrganizedPlayCardLink(
            title: "Organized Play", downloadURL: URL(string: "https://paizo.com/downloadOrgPlayCard")!)
        _ = try await client.cardPDF(from: link)
        #expect(progress.expected == 1 && progress.answered == 1)
    }

    @Test func boonPDFsAreLeftToTheirOwnCount() async throws {
        let stub = try stub()
        stub.on("boonDownload") { HTTPResponse(data: Data("%PDF boon".utf8)) }
        let progress = RefreshProgress()
        let client = OrganizedPlayClient(http: stub, credentials: InMemoryCredentialStore(), tally: progress)
        var fields = BoonFields()
        fields.name = "Wayfinder"
        fields.downloadURL = URL(string: "https://paizo.com/boonDownload")!
        _ = try await client.pdf(for: Boon(fields: fields))
        #expect(progress.expected == 0 && progress.answered == 0)
    }

    @Test(arguments: [
        (PageRange(first: 1, last: 50, total: 200), 3),
        (PageRange(first: 1, last: 50, total: 50), 0),
        (PageRange(first: 1, last: 50, total: 51), 1),
        (PageRange(first: 1, last: 50, total: 100_000), 9)
    ])
    func thePagesStillToReadComeFromTheRange(range: PageRange, pages: Int) {
        #expect(OrganizedPlayClient.pagesAfter(range, maximum: 9) == pages)
    }

    @Test func aPageWithoutARangeHasNoPagesAfterIt() {
        #expect(OrganizedPlayClient.pagesAfter(nil, maximum: 9) == 0)
    }

    @Test func aRefreshStartsTheBarOver() async throws {
        let live = AccountSession.LiveAccount(
            store: InMemoryCredentialStore(account), settings: InMemorySettingsStorage(), http: try stub(),
            repository: InMemoryCharacterRepository(), retry: .none)
        let progress = try #require(live.progress)
        let session = AccountSession(live: live)
        #expect(session.store.refreshProgress === progress)
        await session.store.refresh()
        let first = progress.answered
        #expect(first > 0 && progress.expected == first)
        // The reward lists are read after a refresh, once, and not again until they are old.
        await session.store.waitForRewards()
        await session.store.refresh()
        #expect(progress.answered == first && progress.expected == first)
    }
}

/// Warhorn and the pacing tests know no sessions.
extension SlowHTTPClient {
    func freshSession() -> HTTPClient { self }
    func forgetSession() async { /* No cookies to drop. */ }
}

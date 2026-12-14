import Foundation
import TablesideAccounts
import Testing
@testable import ChronicleKeeperKit

/// The status bar says what the calls wait on, so a slow paizo.com doesn't look like a hung app (#158).
struct CallNoteTests {
    /// Records each note, and lets a stub wait until a given one has been given.
    private actor Notes: RequestTally {
        private(set) var given: [String?] = []
        private var waiting: [(String, CheckedContinuation<Void, Never>)] = []

        func expect(_ count: Int) {}
        func received() {}

        func note(_ text: String?) {
            given.append(text)
            for (wanted, continuation) in waiting where wanted == text { continuation.resume() }
            waiting.removeAll { $0.0 == text }
        }

        func until(_ text: String) async {
            if given.contains(text) { return }
            await withCheckedContinuation { waiting.append((text, $0)) }
        }
    }

    /// Answers only once the slow note is up, as a paizo.com that takes its time would.
    private struct SlowHTTPClient: HTTPClient {
        let notes: Notes
        let base: HTTPClient

        func send(_ request: URLRequest) async throws -> HTTPResponse {
            await notes.until(CallNote.slow)
            return try await base.send(request)
        }

        func freshSession() -> HTTPClient { SlowHTTPClient(notes: notes, base: base.freshSession()) }
        func forgetSession() async { await base.forgetSession() }
    }

    @Test func aRetrySaysWhenItTriesAgain() {
        let note = CallNote.retrying(2, of: 5, after: .seconds(2))
        #expect(note == "paizo.com stumbled. Trying again in 2 seconds (2 of 5)…")
        #expect(CallNote.retrying(1, of: 5, after: .seconds(1)).contains("in 1 second (1 of 5)"))
    }

    @Test func theRetryPolicyTellsOfEachRetryBeforeItsWait() async throws {
        let policy = RetryPolicy(retries: 5, step: .seconds(1)) { _ in }
        var heard: [(Int, Duration)] = []
        var tries = 0
        let made = try await policy.run(onRetry: { heard.append(($0, $1)) }, {
            tries += 1
            if tries < 3 { throw OrganizedPlayError.signInPageMissing }
            return tries
        })
        #expect(made == 3)
        #expect(heard.map(\.0) == [1, 2])
        #expect(heard.map(\.1) == [.seconds(1), .seconds(2)])
    }

    @Test func aRetriedStepNotesItsRetryAndClearsItAfter() async throws {
        let stub = try OrganizedPlayClientTests().signedInStub()
        let summary = try Fixture.text("summary")
        var answered = 0
        stub.on("myAccount/player") {
            answered += 1
            return HTTPResponse(data: Data(summary.utf8), statusCode: answered == 1 ? 503 : 200)
        }
        let notes = Notes()
        let client = OrganizedPlayClient(
            http: stub, credentials: InMemoryCredentialStore(), tally: notes,
            retry: RetryPolicy(retries: 5, step: .seconds(1)) { _ in }, slowAnswer: .seconds(3600))
        _ = try await client.fetchAccount()
        #expect(await notes.given == [
            CallNote.retrying(1, of: 5, after: .seconds(1)), CallNote.retrying(1, of: 5), nil
        ])
    }

    @Test func aSlowAnswerIsNotedWhileItIsAwaitedAndClearedAfter() async throws {
        let notes = Notes()
        let http = SlowHTTPClient(notes: notes, base: try OrganizedPlayClientTests().signedInStub())
        let client = OrganizedPlayClient(
            http: http, credentials: InMemoryCredentialStore(), tally: notes, slowAnswer: .zero)
        let page = try #require(URL(string: "https://paizo.com/myAccount/player"))
        let pdf = try await client.cardPDF(from: OrganizedPlayCardLink(title: "Venture-Captain", downloadURL: page))
        #expect(pdf == nil)
        let given = await notes.given
        #expect(given.first == CallNote.slow)
        #expect(given.last == .some(nil))
    }

    /// The note reaches the status bar's progress through the client's tally, and a new refresh clears it.
    @MainActor @Test func aNoteReachesTheBarAndANewRefreshClearsIt() async {
        let progress = RefreshProgress()
        let tally: any RequestTally = progress
        await tally.note("paizo.com stumbled.")
        #expect(progress.note == "paizo.com stumbled.")
        progress.reset()
        #expect(progress.note == nil)
    }
}

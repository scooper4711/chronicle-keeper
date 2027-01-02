import Foundation
import struct OrganizedPlay.PaizoRetries
import TablesideAccounts
import Testing
@testable import ChronicleKeeperAccount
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
            await notes.until(PaizoRetries.slowMessage)
            return try await base.send(request)
        }

        func freshSession() -> HTTPClient { SlowHTTPClient(notes: notes, base: base.freshSession()) }
        func forgetSession() async { await base.forgetSession() }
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
            retry: PaizoRetries(retries: 5, step: .seconds(1)) { _ in }, slowAnswer: .seconds(3600))
        _ = try await client.fetchAccount()
        #expect(await notes.given == [
            PaizoRetries.message(retry: 1, of: 5, after: .seconds(1)), PaizoRetries.message(retry: 1, of: 5), nil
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
        #expect(given.first == PaizoRetries.slowMessage)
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

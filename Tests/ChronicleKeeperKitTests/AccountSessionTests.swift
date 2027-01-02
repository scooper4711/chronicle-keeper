import Foundation
import TablesideAccounts
import TablesideShared
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperDemo
@testable import ChronicleKeeperKit

@MainActor
struct AccountSessionTests {
    private let account = Credentials(email: "player@example.com", password: "s3cret")

    /// paizo.com as the stub answers it: `acceptsSignIn` decides whether the account pages come back after signing in.
    private func live(
        acceptsSignIn: Bool, credentials: CredentialStore = InMemoryCredentialStore()
    ) throws -> AccountSession.LiveAccount {
        let stub = StubHTTPClient()
        let summary = try Fixture.text("summary")
        let signIn = try Fixture.text("sign-in")
        let page1 = try Fixture.text("sessions-page1")
        let page2 = try Fixture.text("sessions-page2-ajax")
        let accountPage = acceptsSignIn ? summary : signIn
        stub.on("myAccount/player") { HTTPResponse(data: Data(accountPage.utf8)) }
        stub.on("myAccount/allsessions") { HTTPResponse(data: Data(page1.utf8)) }
        let boons = try Fixture.text("boons")
        stub.on("myAccount/rewards") { HTTPResponse(data: Data(boons.utf8)) }
        stub.on("/ajax/") { HTTPResponse(data: Data(page2.utf8)) }
        stub.on("DirectAction/signIn") { HTTPResponse(data: Data(signIn.utf8)) }
        // A refused sign-in shows the form again; an accepted one answers with something else.
        let reply = acceptsSignIn ? "<html></html>" : signIn
        stub.on("/ajax/", method: "POST") { HTTPResponse(data: Data(reply.utf8)) }
        return AccountSession.LiveAccount(
            store: credentials, settings: InMemorySettingsStorage(), http: stub,
            repository: InMemoryCharacterRepository(), retry: .none)
    }

    @Test func startsSignedOutWithoutSavedCredentials() throws {
        let session = AccountSession(live: try live(acceptsSignIn: true))
        #expect(session.mode == .signedOut)
        #expect(!session.canRefresh)
    }

    @Test func startsSignedInWithSavedCredentials() throws {
        let session = AccountSession(live: try live(acceptsSignIn: true, credentials: InMemoryCredentialStore(account)))
        #expect(session.mode == .signedIn(email: "player@example.com"))
        #expect(session.canRefresh)
    }

    @Test func signingInReadsTheAccount() async throws {
        let credentials = InMemoryCredentialStore()
        let session = AccountSession(live: try live(acceptsSignIn: true, credentials: credentials))
        try await session.signIn(account)
        #expect(session.mode == .signedIn(email: "player@example.com"))
        #expect(session.state == .signedIn(email: "player@example.com"))
        #expect(credentials.load() == account)
        await session.store.refresh()
        #expect(session.store.roster.characters.count == 9)
    }

    @Test func aRejectedSignInStaysSignedOutAndSaysWhy() async throws {
        let credentials = InMemoryCredentialStore()
        let session = AccountSession(live: try live(acceptsSignIn: false, credentials: credentials))
        let reason = FailureMessage.text(for: OrganizedPlayError.signInRejected(paizoSays: ""))
        await #expect(throws: SignInFailure(message: reason)) { try await session.signIn(account) }
        #expect(reason.contains(FailureMessage.remedy))
        #expect(session.mode == .signedOut)
        #expect(session.state == .signedOut)
        #expect(!session.isSigningIn)
        #expect(credentials.load() == nil)
    }

    @Test func aSignInCanceledWhilePaizoAnswersKeepsNothing() async throws {
        let credentials = InMemoryCredentialStore()
        let session = AccountSession(live: try live(acceptsSignIn: true, credentials: credentials))
        let attempt = Task { try await session.signIn(account) }
        attempt.cancel()
        await #expect(throws: CancellationError.self) { try await attempt.value }
        #expect(session.mode == .signedOut)
        #expect(credentials.load() == nil)
    }

    @Test func signingInAsSomeoneElseForgetsTheFirstAccountsCharacters() async throws {
        let session = AccountSession(live: try live(acceptsSignIn: true, credentials: InMemoryCredentialStore(account)))
        await session.store.refresh()
        #expect(!session.store.roster.characters.isEmpty)
        try await session.signIn(Credentials(email: "other@example.com", password: "an0ther"))
        #expect(session.mode == .signedIn(email: "other@example.com"))
        #expect(session.store.roster.characters.isEmpty)
        #expect(session.store.lastRefresh == nil)
    }

    @Test func signingInAgainAsTheSameAccountKeepsItsCharacters() async throws {
        let session = AccountSession(live: try live(acceptsSignIn: true, credentials: InMemoryCredentialStore(account)))
        await session.store.refresh()
        try await session.signIn(Credentials(email: "Player@Example.com", password: "s3cret"))
        #expect(session.store.roster.characters.count == 9)
    }

    @Test func signingOutForgetsThePasswordAndTheAccount() async throws {
        let credentials = InMemoryCredentialStore()
        let session = AccountSession(live: try live(acceptsSignIn: true, credentials: credentials))
        try await session.signIn(account)
        await session.store.refresh()
        try await session.signOut()
        #expect(session.mode == .signedOut)
        #expect(credentials.load() == nil)
        #expect(session.store.roster.characters.isEmpty)
    }

    @Test func aKeychainThatKeepsThePasswordKeepsTheAccountAndSaysWhy() async throws {
        let credentials = StubbornCredentialStore(account)
        let session = AccountSession(live: try live(acceptsSignIn: true, credentials: credentials))
        await #expect(throws: StubbornCredentialStore.Refusal.self) { try await session.signOut() }
        #expect(session.mode == .signedIn(email: "player@example.com"))
        await session.signOutOrSayWhy()
        #expect(session.store.errorMessage == StubbornCredentialStore.Refusal().localizedDescription)
    }

    @Test func theAccountSettingsNamePaizoOrganizedPlay() throws {
        let session = AccountSession(live: try live(acceptsSignIn: true, credentials: InMemoryCredentialStore(account)))
        #expect(session.serviceName == "Paizo Organized Play")
        #expect(session.accountName == "Paizo Organized Play Account")
        #expect(session.kind == .emailAndPassword)
        #expect(session.suggestedEmail == "player@example.com")
        #expect(session.footnote?.contains("Keychain") == true)
        #expect(session.signOutMessage.contains("password"))
    }

    @Test func theDemoIsSignedInAsTheDemoAccountAndSigningOutLeavesIt() async throws {
        let session = AccountSession(live: try live(acceptsSignIn: true))
        session.startDemo()
        #expect(session.state == .signedIn(email: "the demo account"))
        #expect(session.suggestedEmail.isEmpty)
        #expect(session.signOutMessage == "This leaves the demo account.")
        try await session.signOut()
        #expect(!session.isDemo)
        #expect(session.state == .signedOut)
    }

    @Test func theDemoShowsTheDemoAccountAndLeavesAgain() async throws {
        let session = AccountSession(live: try live(acceptsSignIn: true, credentials: InMemoryCredentialStore(account)))
        session.startDemo()
        #expect(session.isDemo)
        await session.store.refresh()
        #expect(session.store.roster.characters.count == DemoAccount.characters.count)
        session.leaveDemo()
        #expect(session.mode == .signedIn(email: "player@example.com"))
    }

    @Test func leavingTheDemoWithoutAnAccountShowsSignedOut() throws {
        let session = AccountSession(live: try live(acceptsSignIn: true))
        session.leaveDemo()
        #expect(session.mode == .signedOut)
        session.startDemo()
        session.leaveDemo()
        #expect(session.mode == .signedOut)
    }
}

struct DemoAccountTests {
    @Test func everyDemoSessionBelongsToADemoCharacter() {
        let snapshot = DemoAccount.snapshot()
        let roster = CharacterRoster(summaries: snapshot.characters, sessions: snapshot.sessions)
        #expect(roster.unmatchedSessions.isEmpty)
        #expect(roster.characters.allSatisfy { $0.summary.number.hasPrefix(DemoAccount.playerNumber) })
    }

    @Test func theDemoShowsEveryKindOfRow() {
        let sessions = DemoAccount.snapshot().sessions
        #expect(sessions.contains { $0.isGameMaster })
        #expect(sessions.contains { $0.reputation == nil })
        let kinds = Set(sessions.map { AdventureClassifier.kind(of: $0.adventure) })
        #expect(kinds.isSuperset(of: [.scenario, .questSeries2, .bounty]))
    }

    @Test func anAdventureKeepsOneProductIDAcrossCharacters() {
        let lanternFair = DemoAccount.snapshot().sessions.filter { $0.adventure.title.contains("Lantern Fair") }
        #expect(lanternFair.count == 3)
        #expect(Set(lanternFair.map(\.adventure.productID)).count == 1)
    }
}

@MainActor
struct CharacterStoreAttemptTests {
    private struct Failure: Error, LocalizedError {
        var errorDescription: String? { "Saving the portrait failed: disk full" }
    }

    @Test func attemptReturnsTheValueOrShowsTheError() {
        let store = CharacterStore(repository: InMemoryCharacterRepository()) { DemoAccount.snapshot() }
        #expect(store.attempt { 42 } == 42)
        #expect(store.errorMessage == nil)
        #expect(store.attempt { () throws -> Int in throw Failure() } == nil)
        #expect(store.errorMessage == "Saving the portrait failed: disk full")
    }
}

@MainActor
struct DemoChroniclesTests {
    @Test func theDemosNewestSessionGetsAChronicleSheet() async throws {
        let store = CharacterStore(repository: InMemoryCharacterRepository()) { DemoAccount.snapshot() }
        await store.refresh()
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("demo-chronicle-tests-\(UUID().uuidString)")
        let library = ChronicleLibrary(folder: folder)
        try DemoChronicles.addSheet(to: library)
        store.useChronicleLibrary(library)
        let newest = try #require(store.roster.characters.first?.sessions.first)
        let sheet = try #require(store.chronicleFiles[newest.id])
        #expect(store.chronicleFiles.count == 1)
        #expect(try Data(contentsOf: sheet).starts(with: Data("%PDF".utf8)))
    }

    /// Pip has a sheet for a session paizo.com doesn't list yet (R1.14), of an adventure Valeria has played.
    @Test func theDemoHasASheetAheadOfItsReport() async throws {
        let store = CharacterStore(repository: InMemoryCharacterRepository(settings: DemoWealth.settings)) {
            DemoAccount.snapshot()
        }
        store.load()
        await store.refresh()
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("demo-chronicle-tests-\(UUID().uuidString)")
        let library = ChronicleLibrary(folder: folder)
        try DemoChronicles.addSheet(to: library)
        store.useChronicleLibrary(library)
        let pip = try #require(store.roster.characters.first { $0.name == "Pip Underbough" })
        let unreported = try #require(pip.sessions.first { !$0.isReported })
        #expect(pip.unreportedCount == 1)
        #expect(unreported.titleWithLevels == "#6-05: Ashes Over Highhelm (1–4)")
        #expect(pip.settings.wealth.earned[DemoChronicles.unreportedKey] == 1_400)
        #expect(store.chronicleFiles[unreported.id] != nil)
        #expect(store.chronicleFiles.count == 2)
        #expect(store.sheetWarnings(for: unreported.session, record: pip).isEmpty)
    }

    /// The demo's sheet names Pip's number on Valeria's session, and its gold is in her ledger.
    @Test func theDemosSheetHasAReadingWithAWarningToClear() async throws {
        let store = CharacterStore(repository: InMemoryCharacterRepository(settings: DemoWealth.settings)) {
            DemoAccount.snapshot()
        }
        store.load()
        await store.refresh()
        let valeria = try #require(store.roster.characters.first)
        let newest = try #require(valeria.sessions.first).session
        #expect(newest.keyWithinCharacter == DemoChronicles.sessionKey)
        let warnings = store.sheetWarnings(for: newest, record: valeria)
        #expect(warnings.map(\.kind) == [.character])
        #expect(warnings.first?.message.contains("Pip Underbough") == true)
        #expect(valeria.settings.wealth.earned[DemoChronicles.sessionKey] == DemoChronicles.reading.funds)
    }
}

/// A Keychain that won't let go of the password.
private struct StubbornCredentialStore: CredentialStore {
    struct Refusal: Error, LocalizedError {
        var errorDescription: String? { "Removing the paizo.com password from the Keychain failed: locked" }
    }

    private let kept: Credentials

    init(_ kept: Credentials) { self.kept = kept }

    func load() -> Credentials? { kept }
    func save(_ credentials: Credentials) throws { /* Keeps the first password. */ }
    func delete() throws { throw Refusal() }
}

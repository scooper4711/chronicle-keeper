import CloudKit
import Foundation
import TablesideAccounts
import Testing
@testable import ChronicleKeeperKit

private let number = "123456-2001"

/// A folder of the test's own, with a sync state in it when the test gives one. The test removes it at its end.
private struct SyncFolder {
    let url = FileManager.default.temporaryDirectory.appending(path: "sync-state-\(UUID().uuidString)")
    var file: SyncLedgerFile { SyncLedgerFile(url: url.appending(path: "sync-state.json")) }

    init(state: String? = nil) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        if let state { try Data(state.utf8).write(to: file.url) }
    }

    /// A folder in the file's place: something is there, and its bytes can't be read.
    func blockState() throws {
        try FileManager.default.createDirectory(at: file.url, withIntermediateDirectories: true)
    }

    func remove() { try? FileManager.default.removeItem(at: url) }
}

private func agreedLedger(notes: String) -> SyncLedger {
    var ledger = SyncLedger()
    ledger.entries[number] = SyncLedger.Entry(systemFields: nil, ancestor: CharacterSettings(notes: notes))
    return ledger
}

struct SyncLedgerFileTests {
    @Test func aMissingStateStartsEmptyAndSaysNothing() throws {
        let folder = try SyncFolder()
        defer { folder.remove() }
        let opened = try folder.file.open()
        #expect(opened.ledger.entries.isEmpty)
        #expect(!opened.startedOver)
    }

    @Test func aSavedStateIsReadBack() throws {
        let folder = try SyncFolder()
        defer { folder.remove() }
        try folder.file.write(agreedLedger(notes: "agreed"))
        let opened = try folder.file.open()
        #expect(opened.ledger.entries[number]?.agreed.notes == "agreed")
        #expect(!opened.startedOver)
    }

    @Test func anEngineStateThatDoesntDecodeLeavesWhatWasAgreed() throws {
        let encoded = try JSONEncoder().encode(agreedLedger(notes: "agreed").entries)
        let entries = try #require(String(bytes: encoded, encoding: .utf8))
        let folder = try SyncFolder(state: #"{"engineState":"from another OS","entries":\#(entries)}"#)
        defer { folder.remove() }
        let opened = try folder.file.open()
        #expect(opened.ledger.engineState == nil)
        #expect(opened.ledger.entries[number]?.agreed.notes == "agreed")
        #expect(!opened.startedOver)
    }

    @Test(arguments: ["not json", #"{"entries":"not a dictionary"}"#])
    func aStateThatDoesntDecodeIsSetAsideForAFreshOne(_ state: String) throws {
        let folder = try SyncFolder(state: state)
        defer { folder.remove() }
        let opened = try folder.file.open()
        #expect(opened.startedOver)
        #expect(opened.ledger.entries.isEmpty)
        #expect(try String(contentsOf: folder.file.setAside, encoding: .utf8) == state)
        #expect(try !folder.file.open().startedOver)
    }

    @Test func aStateWhoseBytesCantBeReadIsLeftAlone() throws {
        let folder = try SyncFolder()
        defer { folder.remove() }
        try folder.blockState()
        #expect(throws: SettingsSyncError.self) { try folder.file.open() }
        #expect(!FileManager.default.fileExists(atPath: folder.file.setAside.path()))
    }

    @Test func nothingStartsOverWhenTheOldStateCantBeSetAside() throws {
        let folder = try SyncFolder(state: "not json")
        defer { folder.remove() }
        try FileManager.default.createDirectory(at: folder.file.setAside, withIntermediateDirectories: true)
        #expect(throws: SettingsSyncError.self) { try folder.file.open() }
        #expect(try String(contentsOf: folder.file.url, encoding: .utf8) == "not json")
    }
}

struct SignInTests {
    @Test func theFirstSignInWithoutEngineStateKeepsWhatWasAgreed() {
        var core = SettingsSyncCore(ledger: agreedLedger(notes: "agreed"))
        core.signedIn()
        #expect(core.ledger.entries[number]?.agreed.notes == "agreed")
    }

    @Test func aLaterSignInForgetsTheServer() {
        var core = SettingsSyncCore(ledger: agreedLedger(notes: "agreed"))
        core.signedIn()
        core.signedIn()
        #expect(core.ledger.entries.isEmpty)
    }
}

@MainActor
struct SyncStartTests {
    private func session(in folder: SyncFolder) -> AccountSession {
        let credentials = InMemoryCredentialStore()
        return AccountSession(live: AccountSession.LiveAccount(
            client: OrganizedPlayClient(http: StubHTTPClient(), credentials: credentials),
            credentials: credentials, repository: FileCharacterRepository(folder: folder.url)))
    }

    /// Starts as the app does, without CloudKit's engine, which a test can't have.
    private let start: AccountSession.SyncStarter = { store, folder in
        try SettingsSync(store: store, portraits: PortraitStore(folder: folder), folder: folder)
    }

    @Test func aReadableStateSyncsWithoutANotice() async throws {
        let folder = try SyncFolder()
        defer { folder.remove() }
        let session = session(in: folder)
        await session.startSync(with: start)
        #expect(session.sync != nil)
        #expect(session.syncNotice == nil)
    }

    @Test func startingOverTellsTheUser() async throws {
        let folder = try SyncFolder(state: "not json")
        defer { folder.remove() }
        let session = session(in: folder)
        await session.startSync(with: start)
        #expect(session.sync != nil)
        #expect(session.syncNotice == SettingsSync.startedOverMessage)
    }

    @Test func syncingStartsOnceTheStateCanBeRead() async throws {
        let folder = try SyncFolder()
        defer { folder.remove() }
        try folder.blockState()
        let session = session(in: folder)
        await session.startSync(with: start)
        #expect(session.sync == nil)
        #expect(session.liveStore.errorMessage?.hasPrefix("Syncing with iCloud failed") == true)
        try FileManager.default.removeItem(at: folder.file.url)
        await session.retrySync(with: start)
        #expect(session.sync != nil)
        #expect(session.liveStore.errorMessage == nil)
    }

    @Test func syncingStartsOnceTheSettingsCanBeRead() async throws {
        let folder = try SyncFolder()
        defer { folder.remove() }
        let settings = folder.url.appending(path: "settings.json")
        try FileManager.default.createDirectory(at: settings, withIntermediateDirectories: true)
        let session = session(in: folder)
        let reason = session.liveStore.errorMessage
        await session.startSync(with: start)
        #expect(session.sync == nil)
        #expect(session.liveStore.errorMessage == reason)
        try FileManager.default.removeItem(at: settings)
        await session.retrySync(with: start)
        #expect(session.sync != nil)
        #expect(session.liveStore.canSaveSettings)
    }

    /// The tests name no iCloud container, like a build without one.
    @Test func aBuildWithoutICloudKeepsItsDataHereAndSaysNothing() async throws {
        let folder = try SyncFolder()
        defer { folder.remove() }
        let session = session(in: folder)
        await session.startSync(portraits: PortraitStore(folder: folder.url))
        #expect(session.sync == nil)
        #expect(session.syncNotice == nil)
        #expect(session.liveStore.errorMessage == nil)
    }

    @Test func tryingAgainClearsTheOldRefusal() async throws {
        let folder = try SyncFolder()
        defer { folder.remove() }
        try folder.blockState()
        let session = session(in: folder)
        await session.startSync(with: start)
        #expect(session.syncRefusal != nil)
        await session.retrySync(portraits: PortraitStore(folder: folder.url))
        #expect(session.syncRefusal == nil)
        #expect(session.liveStore.errorMessage == nil)
    }

    @Test func nothingIsTriedAgainWithoutARefusal() async throws {
        let folder = try SyncFolder()
        defer { folder.remove() }
        let session = session(in: folder)
        await session.retrySync(with: start)
        #expect(session.sync == nil)
    }
}

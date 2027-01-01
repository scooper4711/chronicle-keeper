import CloudKit
import Foundation
import TablesideAccounts
import TablesideShared
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

private let number = "123456-2001"
private let other = "123456-2002"

/// Stands in for CloudKit's engine: what would go up, in order.
private final class RecordingQueue: SyncQueue, @unchecked Sendable {
    private(set) var waiting: [SyncUpload] = []

    func add(_ upload: SyncUpload) {
        if upload != SyncUpload() { waiting.append(upload) }
    }

    func remove(_ number: String) {
        waiting = waiting.map { SyncUpload(makesZone: $0.makesZone, numbers: $0.numbers.filter { $0 != number }) }
    }

    func removeAll() { waiting = [] }

    /// Everything the device has: the zone, then each character.
    var hasEverything: Bool {
        waiting.count == 1 && waiting[0].makesZone && waiting[0].numbers.sorted() == [number, other]
    }
}

/// What deleting the app's iCloud data means for a device with two characters (#300).
@MainActor
struct SyncPauseTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "sync-pause-\(UUID().uuidString)")
    private let queue = RecordingQueue()

    /// A session that synced before, as its app starts.
    private func startedSession() async throws -> AccountSession {
        let session = AccountSession(live: AccountSession.LiveAccount(
            store: InMemoryCredentialStore(), settings: InMemorySettingsStorage(), http: StubHTTPClient(),
            repository: FileCharacterRepository(folder: folder), retry: .none))
        let queue = queue
        await session.startSync { store, folder in
            let sync = try SettingsSync(store: store, portraits: PortraitStore(folder: folder), folder: folder)
            await sync.start(with: queue, isFirstStart: false)
            return sync
        }
        return session
    }

    /// The same with two characters' notes, and nothing waiting to go up.
    private func syncedSession() async throws -> AccountSession {
        let session = try await startedSession()
        session.liveStore.update(number) { $0.notes = "mine" }
        session.liveStore.update(other) { $0.notes = "other" }
        queue.removeAll()
        return session
    }

    private func removeFolder() { try? FileManager.default.removeItem(at: folder) }

    @Test func aDeletionByTheUserPausesAndKeepsWhatIsHere() async throws {
        defer { removeFolder() }
        let session = try await syncedSession()
        let sync = try #require(session.sync)
        await sync.changed(number)
        await sync.zoneDeleted(for: .purged)
        #expect(queue.waiting.isEmpty)
        #expect(session.isSyncPaused && session.syncNotice == .paused)
        #expect(session.liveStore.settings(for: number).notes == "mine")
    }

    @Test func aSaveAnsweredWithTheUsersDeletionPauses() async throws {
        defer { removeFolder() }
        let session = try await syncedSession()
        await session.sync?.settle(SyncSettlement(resends: [other], isZoneMissing: true, isDeletedByUser: true))
        #expect(queue.waiting.isEmpty)
        #expect(session.isSyncPaused && session.syncNotice == .paused)
    }

    @Test func aSaveThatFindsNoZoneMakesItAgain() async throws {
        defer { removeFolder() }
        let session = try await syncedSession()
        await session.sync?.settle(SyncSettlement(resends: [number], isZoneMissing: true))
        #expect(queue.waiting == [SyncUpload(makesZone: true, numbers: [number])])
        #expect(!session.isSyncPaused)
    }

    @Test(arguments: [CKDatabase.DatabaseChange.Deletion.Reason.deleted, .encryptedDataReset])
    func aZoneDeletedAnyOtherWayIsUploadedAgain(reason: CKDatabase.DatabaseChange.Deletion.Reason) async throws {
        defer { removeFolder() }
        let session = try await syncedSession()
        await session.sync?.zoneDeleted(for: reason)
        #expect(queue.hasEverything)
        #expect(!session.isSyncPaused && session.syncNotice == nil)
    }

    @Test func nothingGoesUpAtTheNextLaunchAndTheAlertDoesntComeBack() async throws {
        defer { removeFolder() }
        let session = try await syncedSession()
        await session.sync?.zoneDeleted(for: .purged)
        await session.closeSyncNotice()
        // What the engine's own state still held.
        queue.add(SyncUpload(makesZone: true, numbers: [number]))
        let next = try await startedSession()
        #expect(next.liveStore.settings(for: number).notes == "mine")
        #expect(queue.waiting.isEmpty)
        #expect(next.isSyncPaused && next.syncNotice == nil)
    }

    /// Over another sheet the system can drop an alert, and the app can be quit before it comes up.
    @Test func anAlertNobodyClosedComesBackAtTheNextLaunch() async throws {
        defer { removeFolder() }
        await (try await syncedSession()).sync?.zoneDeleted(for: .purged)
        let next = try await startedSession()
        #expect(next.isSyncPaused && next.syncNotice == .paused)
    }

    @Test func neitherAnEditNorAMergeSendsAnythingWhilePaused() async throws {
        defer { removeFolder() }
        let session = try await syncedSession()
        let sync = try #require(session.sync)
        await sync.zoneDeleted(for: .purged)
        await sync.changed(number)
        // Another device, on an older version, put its copy back.
        let theirs = try SettingsSyncCore().record(
            for: number, settings: CharacterSettings(defaultTrack: .slow), portraitFile: nil)
        await sync.merge([theirs])
        #expect(session.liveStore.settings(for: number).notes == "mine")
        #expect(session.liveStore.settings(for: number).defaultTrack == .slow)
        #expect(queue.waiting.isEmpty && session.isSyncPaused)
    }

    @Test func turningItBackOnSendsEverythingTheZoneFirst() async throws {
        defer { removeFolder() }
        let session = try await syncedSession()
        await session.sync?.zoneDeleted(for: .purged)
        await session.resumeSync()
        #expect(queue.hasEverything)
        #expect(!session.isSyncPaused && session.syncNotice == nil)
        let next = try await startedSession()
        #expect(!next.isSyncPaused)
    }
}

/// The pause in `SettingsSyncCore`, and in the file.
struct StoredPauseTests {
    private func notes(_ text: String) -> CharacterSettings { CharacterSettings(notes: text) }

    @Test func signingOutAndInKeepsThePause() {
        var core = SettingsSyncCore()
        core.pause()
        core.forgetServer()
        core.signedIn()
        core.signedIn()
        #expect(core.ledger.isPaused)
        #expect(core.allowed(SyncUpload(makesZone: true, numbers: [number])) == SyncUpload())
    }

    /// Records that came in while paused have copies on the server: what goes up without them conflicts, and merges.
    @Test func afterThePauseAConflictWithAnotherDevicesCopyMerges() throws {
        var core = SettingsSyncCore()
        core.pause()
        let theirs = try core.record(for: number, settings: CharacterSettings(defaultTrack: .slow), portraitFile: nil)
        _ = core.merge([theirs], into: [number: notes("mine")])
        core.resume()
        #expect(core.ledger.entries.isEmpty)
        #expect(core.unsynced(in: [number: notes("mine")]) == [number])
        let merged = core.merge([theirs], into: [number: notes("mine")])
        #expect(merged.changes[number]?.notes == "mine" && merged.changes[number]?.defaultTrack == .slow)
        #expect(merged.uploads == [number])
    }

    /// Without a pause the file is as 1.5.0 writes it, which `SavedFormatTests` holds as well.
    @Test func theFileHasThePauseOnlyWhilePaused() throws {
        var core = SettingsSyncCore()
        let unpaused = try JSONEncoder().encode(core.ledger)
        #expect(String(bytes: unpaused, encoding: .utf8)?.contains("pause") == false)
        core.pause()
        core.pauseSaid()
        let read = try JSONDecoder().decode(SyncLedger.self, from: JSONEncoder().encode(core.ledger))
        #expect(read.pause == .said)
    }

    @Test func aFileFrom150IsReadWithoutAPause() throws {
        let entry = SyncLedger.Entry(systemFields: nil, ancestor: notes("agreed"))
        let encoded = try JSONEncoder().encode([number: entry])
        let entries = try #require(String(bytes: encoded, encoding: .utf8))
        let ledger = try JSONDecoder().decode(SyncLedger.self, from: Data(#"{"entries":\#(entries)}"#.utf8))
        #expect(!ledger.isPaused && ledger.entries[number]?.agreed.notes == "agreed")
    }

    /// Also when a later version wrote a pause this one doesn't know.
    @Test(arguments: [("unsaid", SyncPause.unsaid), ("said", .said), ("from a later version", .said)])
    func thePauseIsKeptWhenOnlyTheEnginesStateDoesntDecode(text: String, pause: SyncPause) throws {
        let file = #"{"engineState":"from another OS","entries":{},"pause":"\#(text)"}"#
        #expect(try JSONDecoder().decode(SyncLedger.self, from: Data(file.utf8)).pause == pause)
    }
}

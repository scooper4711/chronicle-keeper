import ChronicleKeeperKit
import CloudKit
import Foundation

/// Syncs the user's own data between their devices through CloudKit (plan, "iCloud sync"). The decisions are in
/// `SettingsSyncCore`; this hands records between it, the store and `CKSyncEngine`. Unit tests can't reach this: a
/// container without the entitlement stops the process. So a new decision goes there, not here (#141).
public actor SettingsSync: CKSyncEngineDelegate {
    /// The `Info.plist` key that names the container, in builds signed with the iCloud entitlement only.
    public static let containerKey = "ChronicleKeeperContainer"

    private let store: CharacterStore
    private let portraits: PortraitStore
    private let ledgerFile: SyncLedgerFile
    /// Whether what was last synced couldn't be read, so this device merges as a new one does: its values win.
    nonisolated let startedOver: Bool
    private var core: SettingsSyncCore
    /// The engine, or a test's stand-in; everything that goes up passes `send`.
    private var queue: (any SyncQueue)?
    private var pauseFollower: (@MainActor @Sendable (SyncPause?) -> Void)?
    /// Whether the other devices' changes have come in since the app started.
    public private(set) var hasFetched = false

    /// Opens what was last synced. Throws, and nothing may sync then, when it or the user's settings can't be read:
    /// the engine would pass by records that can't be merged, and never bring them again.
    @MainActor
    init(store: CharacterStore, portraits: PortraitStore, folder: URL) throws {
        guard store.canSaveSettings else { throw SettingsSyncError(failure: "Your settings can't be read.") }
        let file = SyncLedgerFile(url: folder.appendingPathComponent("sync-state.json"))
        let opened = try file.open()
        self.store = store
        self.portraits = portraits
        ledgerFile = file
        startedOver = opened.startedOver
        core = SettingsSyncCore(ledger: opened.ledger)
    }

    /// Starts syncing `store`'s settings; nil when the build names no container or iCloud isn't available, and the
    /// app then keeps its data on this device only. No container is made before the name is checked, as one the
    /// build has no entitlement for stops the app. Throws when a file it needs can't be read now.
    public static func start(
        store: CharacterStore, portraits: PortraitStore, folder: URL
    ) async throws -> SettingsSync? {
        let name = Bundle.main.object(forInfoDictionaryKey: containerKey) as? String ?? ""
        guard !name.isEmpty else { return nil }
        let container = CKContainer(identifier: name)
        guard (try? await container.accountStatus()) == .available else { return nil }
        let sync = try await SettingsSync(store: store, portraits: portraits, folder: folder)
        await sync.attach(to: container.privateCloudDatabase)
        await forwardLocalChanges(of: store, to: sync)
        return sync
    }

    @MainActor private static func forwardLocalChanges(of store: CharacterStore, to sync: SettingsSync) {
        store.onLocalChange = { number in Task { await sync.changed(number) } }
    }

    /// Queues a character's settings to go up.
    public func changed(_ number: String) {
        send(SyncUpload(numbers: [number]))
    }

    /// Tells `follower` whether syncing is paused, now and at each change.
    func followPause(_ follower: @escaping @MainActor @Sendable (SyncPause?) -> Void) async {
        pauseFollower = follower
        await follower(core.ledger.pause)
    }

    /// The user closed the alert about the pause, so it isn't said again.
    func pauseSaid() {
        core.pauseSaid()
        saveLedger()
    }

    /// Syncs again after the user deleted the iCloud data: everything here goes up anew.
    func resume() async {
        core.resume()
        saveLedger()
        await uploadEverything()
        await pauseFollower?(core.ledger.pause)
    }

    private func attach(to database: CKDatabase) async {
        let isFirstStart = core.ledger.engineState == nil
        let configuration = CKSyncEngine.Configuration(
            database: database, stateSerialization: core.ledger.engineState, delegate: self)
        await start(with: CKSyncEngine(configuration), isFirstStart: isFirstStart)
    }

    /// Queues what this device has for iCloud. The engine's state may still hold what waited before a pause.
    func start(with queue: any SyncQueue, isFirstStart: Bool) async {
        self.queue = queue
        if core.ledger.isPaused { queue.removeAll() }
        if isFirstStart { await uploadEverything() } else { await uploadUnsynced() }
    }

    private func send(_ upload: SyncUpload) {
        queue?.add(core.allowed(upload))
    }

    /// Sends what an earlier launch couldn't, as the engine forgets a save the server rejected.
    private func uploadUnsynced() async {
        let settings = await MainActor.run { store.allSettings }
        send(SyncUpload(numbers: core.unsynced(in: settings)))
    }

    private func uploadEverything() async {
        let numbers = await MainActor.run { Array(store.allSettings.keys) }
        send(SyncUpload(makesZone: true, numbers: numbers))
    }

    // MARK: - CKSyncEngineDelegate

    public func handleEvent(_ event: CKSyncEngine.Event, syncEngine _: CKSyncEngine) async {
        switch event {
        case .stateUpdate(let update):
            core.setEngineState(update.stateSerialization)
            saveLedger()
        case .accountChange(let change):
            await accountChanged(change.changeType)
        case .fetchedDatabaseChanges(let changes):
            guard let deletion = changes.deletions.first(where: { $0.zoneID == SettingsRecord.zoneID }) else { return }
            await zoneDeleted(for: deletion.reason)
        case .fetchedRecordZoneChanges(let changes):
            await merge(changes.modifications.map(\.record))
        case .sentRecordZoneChanges(let sent):
            sent.savedRecords.forEach { core.saved($0) }
            await settle(core.settle(sent.failedRecordSaves.map { ($0.record, $0.error) }))
            saveLedger()
        case .didFetchChanges:
            hasFetched = true
        default:
            break
        }
    }

    public func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        guard !core.ledger.isPaused else { return nil }
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        guard !pending.isEmpty else { return nil }
        let settings = await MainActor.run { store.allSettings }
        let records = pending.compactMap { change -> CKRecord? in
            guard case .saveRecord(let id) = change else { return nil }
            return record(for: id.recordName, settings: settings)
        }
        // A change whose character has no settings any more has nothing to send: drop it, or it stays pending.
        let sendable = Set(records.map(\.recordID))
        let dropped = pending.filter { change in
            if case .saveRecord(let id) = change { return !sendable.contains(id) }
            return false
        }
        syncEngine.state.remove(pendingRecordZoneChanges: dropped)
        let byID = Dictionary(uniqueKeysWithValues: records.map { ($0.recordID, $0) })
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: pending.filter { !dropped.contains($0) }) {
            byID[$0]
        }
    }

    // MARK: - Events

    private func record(for number: String, settings: [String: CharacterSettings]) -> CKRecord? {
        guard let value = settings[number] else { return nil }
        let portrait = portraits.existingFile(named: value.portraitFileName)
        return try? core.record(for: number, settings: value, portraitFile: portrait)
    }

    /// Merges records other devices saved, keeps their portraits, and sends back what the merge changed.
    func merge(_ records: [CKRecord]) async {
        // Merging into settings the store couldn't read would record changes the store then refuses.
        guard !records.isEmpty, await MainActor.run(body: { store.canSaveSettings }) else { return }
        let settings = await MainActor.run { store.allSettings }
        let merged = core.merge(records, into: settings)
        merged.portraits.forEach { $0.apply(to: portraits) }
        send(SyncUpload(numbers: merged.uploads))
        for number in merged.heldBack { await holdBack(number) }
        saveLedger()
        await MainActor.run { store.applyRemote(merged.changes) }
    }

    /// Takes back what was queued for a character whose record this build can't read, and says so.
    private func holdBack(_ number: String) async {
        queue?.remove(number)
        await report("A newer version of Chronicle Keeper on another device saved character \(number). Update "
            + "this device to sync that character again.")
    }

    /// Sends again before merging the conflicts, so that one this build can't read is taken back out.
    func settle(_ settlement: SyncSettlement) async {
        if settlement.isDeletedByUser { await startPause() }
        send(SyncUpload(makesZone: settlement.isZoneMissing, numbers: settlement.resends))
        await merge(settlement.conflicts)
        if !settlement.rejection.isEmpty { await report(settlement.rejection) }
    }

    private func report(_ failure: String) async {
        await MainActor.run {
            store.reportFailure(SettingsSyncError(failure: failure))
        }
    }

    private func accountChanged(_ change: CKSyncEngine.Event.AccountChange.ChangeType) async {
        switch change {
        case .signIn:
            core.signedIn()
            saveLedger()
            await uploadEverything()
        case .switchAccounts:
            // The pause was about the other account's data.
            await resume()
        case .signOut:
            core.forgetServer()
            saveLedger()
        @unknown default:
            break
        }
    }

    /// A zone the user deleted stays deleted (#300). One deleted any other way is uploaded again.
    func zoneDeleted(for reason: CKDatabase.DatabaseChange.Deletion.Reason) async {
        guard reason != .purged else { return await startPause() }
        core.forgetServer()
        saveLedger()
        await uploadEverything()
    }

    /// The user deleted the app's iCloud data: nothing goes up until `resume`, and this device keeps its own.
    private func startPause() async {
        guard !core.ledger.isPaused else { return }
        core.pause()
        queue?.removeAll()
        saveLedger()
        await pauseFollower?(core.ledger.pause)
    }

    private func saveLedger() {
        try? ledgerFile.write(core.ledger)
    }
}

extension CKSyncEngine: SyncQueue {
    func add(_ upload: SyncUpload) {
        if upload.makesZone {
            state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: SettingsRecord.zoneID))])
        }
        state.add(pendingRecordZoneChanges: upload.numbers.map { .saveRecord(SettingsRecord.recordID(for: $0)) })
    }

    func remove(_ number: String) {
        state.remove(pendingRecordZoneChanges: [.saveRecord(SettingsRecord.recordID(for: number))])
    }

    func removeAll() {
        state.remove(pendingDatabaseChanges: state.pendingDatabaseChanges)
        state.remove(pendingRecordZoneChanges: state.pendingRecordZoneChanges)
    }
}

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
    private var engine: CKSyncEngine?
    /// Whether the other devices' changes have come in since the app started.
    public private(set) var hasFetched = false

    /// Told once when `startedOver`.
    static let startedOverMessage = "Chronicle Keeper couldn't read what it last synced with iCloud, so it compares "
        + "this device with iCloud again. Where they differ, this device's notes, corrections and gold are kept. "
        + "Check any changes you made lately on another device."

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
        guard !core.unreadable.contains(number) else { return }
        engine?.state.add(pendingRecordZoneChanges: [.saveRecord(SettingsRecord.recordID(for: number))])
    }

    private func attach(to database: CKDatabase) async {
        let isFirstStart = core.ledger.engineState == nil
        let configuration = CKSyncEngine.Configuration(
            database: database, stateSerialization: core.ledger.engineState, delegate: self)
        engine = CKSyncEngine(configuration)
        if isFirstStart { await uploadEverything() } else { await uploadUnsynced() }
    }

    /// Sends what an earlier launch couldn't, as the engine forgets a save the server rejected.
    private func uploadUnsynced() async {
        let settings = await MainActor.run { store.allSettings }
        core.unsynced(in: settings).forEach(changed)
    }

    private func uploadEverything() async {
        let numbers = await MainActor.run { Array(store.allSettings.keys) }
        engine?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: SettingsRecord.zoneID))])
        engine?.state.add(pendingRecordZoneChanges: numbers.map { .saveRecord(SettingsRecord.recordID(for: $0)) })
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
            await zonesDeleted(changes.deletions.filter { $0.zoneID == SettingsRecord.zoneID })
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
    private func merge(_ records: [CKRecord]) async {
        // Merging into settings the store couldn't read would record changes the store then refuses.
        guard !records.isEmpty, await MainActor.run(body: { store.canSaveSettings }) else { return }
        let settings = await MainActor.run { store.allSettings }
        let merged = core.merge(records, into: settings)
        merged.portraits.forEach { $0.apply(to: portraits) }
        merged.uploads.forEach(changed)
        for number in merged.heldBack { await holdBack(number) }
        saveLedger()
        await MainActor.run { store.applyRemote(merged.changes) }
    }

    /// Takes back what was queued for a character whose record this build can't read, and says so.
    private func holdBack(_ number: String) async {
        engine?.state.remove(pendingRecordZoneChanges: [.saveRecord(SettingsRecord.recordID(for: number))])
        await report("A newer version of Chronicle Keeper on another device saved character \(number). Update "
            + "this device to sync that character again.")
    }

    /// Sends again before merging the conflicts, so that one this build can't read is taken back out.
    private func settle(_ settlement: SyncSettlement) async {
        if settlement.isZoneMissing {
            engine?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: SettingsRecord.zoneID))])
        }
        settlement.resends.forEach(changed)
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
            core.forgetServer()
            saveLedger()
            await uploadEverything()
        case .signOut:
            core.forgetServer()
            saveLedger()
        @unknown default:
            break
        }
    }

    /// The user deleted the app's iCloud data: forget the server, and keep this device's data without uploading
    /// it again. A zone deleted any other way is uploaded again.
    private func zonesDeleted(_ deletions: [CKDatabase.DatabaseChange.Deletion]) async {
        guard let deletion = deletions.first else { return }
        core.forgetServer()
        saveLedger()
        if deletion.reason != .purged { await uploadEverything() }
    }

    private func saveLedger() {
        try? ledgerFile.write(core.ledger)
    }
}

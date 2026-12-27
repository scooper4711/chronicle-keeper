import CloudKit

/// What asks to go up to iCloud: characters, by number, and before them the zone that holds them.
struct SyncUpload: Equatable, Sendable {
    var makesZone = false
    var numbers: [String] = []
}

/// What waits to go up. `CKSyncEngine` keeps it; tests have a stand-in, as the engine needs an iCloud account.
protocol SyncQueue: Sendable {
    func add(_ upload: SyncUpload)
    func remove(_ number: String)
    func removeAll()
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

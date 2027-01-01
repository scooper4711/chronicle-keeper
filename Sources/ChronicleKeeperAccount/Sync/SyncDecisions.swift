import ChronicleKeeperKit
import CloudKit
import Foundation

/// What a batch of server records asks for, once `SettingsSyncCore` has merged it.
struct SyncMerge: Equatable {
    /// The settings that changed here, by character number.
    var changes: [String: CharacterSettings] = [:]
    /// The characters whose merged settings the server doesn't have yet.
    var uploads: [String] = []
    /// The characters whose record this build can't read, each named once until the app is started again.
    var heldBack: [String] = []
    var portraits: [PortraitUpdate] = []
}

/// What a merged record means for the portraits on this device.
struct PortraitUpdate: Equatable {
    /// The name of the character's picture, or empty.
    let name: String
    /// The picture that came with the record, to keep under `name`; nil when the merge kept another.
    var incoming: URL?
    /// The picture the character no longer uses, or empty.
    var outdatedName = ""

    init(content: SettingsRecord.Content, merged: CharacterSettings, previous: CharacterSettings?) {
        name = merged.portraitFileName
        if !name.isEmpty, name == content.settings.portraitFileName { incoming = content.portraitFile }
        if let old = previous?.portraitFileName, old != name { outdatedName = old }
    }

    func apply(to portraits: PortraitStore) {
        if let incoming { try? portraits.adopt(file: incoming, as: name) }
        if !outdatedName.isEmpty { try? portraits.remove(fileName: outdatedName) }
    }
}

/// What to do about the saves iCloud refused.
struct SyncSettlement: Equatable {
    /// The server's copies to merge, for saves another device got ahead of.
    var conflicts: [CKRecord] = []
    /// The characters to send again.
    var resends: [String] = []
    /// Whether the server has no zone for the records, so it must be made first.
    var isZoneMissing = false
    /// Whether the user deleted the zone in iCloud's settings: nothing is sent again then.
    var isDeletedByUser = false
    /// The last reason that trying again won't fix, for the user, or empty.
    var rejection = ""
}

extension SettingsSyncCore {
    /// Merges records other devices saved into the settings here. A record this build can't read is held back: its
    /// character isn't sent any more. Otherwise each save would conflict, couldn't be merged and would be sent
    /// again, forever.
    mutating func merge(_ records: [CKRecord], into settings: [String: CharacterSettings]) -> SyncMerge {
        var outcome = SyncMerge()
        for record in records {
            guard let content = SettingsRecord.content(of: record) else {
                let number = record.recordID.recordName
                if SettingsRecord.isCharacterRecord(record), unreadable.insert(number).inserted {
                    outcome.heldBack.append(number)
                }
                continue
            }
            let local = settings[content.number]
            guard let merged = received(record, local: local) else { continue }
            outcome.portraits.append(PortraitUpdate(content: content, merged: merged.settings, previous: local))
            if merged.settings != local { outcome.changes[content.number] = merged.settings }
            if merged.needsUpload { outcome.uploads.append(content.number) }
        }
        return outcome
    }

    /// A conflict is merged as a fetched record is; a record or zone the server lacks goes up again. The engine
    /// retries a temporary failure by itself, and anything else goes up again at the next launch.
    mutating func settle(_ failures: [(record: CKRecord, error: CKError)]) -> SyncSettlement {
        var outcome = SyncSettlement()
        for (record, error) in failures {
            let number = record.recordID.recordName
            switch error.code {
            case .serverRecordChanged:
                if let server = error.serverRecord { outcome.conflicts.append(server) }
                outcome.resends.append(number)
            case .zoneNotFound, .unknownItem:
                if error.code == .zoneNotFound { outcome.isZoneMissing = true }
                forgetServerCopy(of: number)
                outcome.resends.append(number)
            case .userDeletedZone:
                outcome.isDeletedByUser = true
            default:
                if !Self.isTemporary(error.code) { outcome.rejection = error.localizedDescription }
            }
        }
        return outcome
    }
}

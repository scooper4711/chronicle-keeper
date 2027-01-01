import ChronicleKeeperKit
import CloudKit
import Foundation

/// What syncing remembers between launches, kept in `sync-state.json` beside the user's settings.
public struct SyncLedger: Codable, Sendable {
    /// The engine's own state; nil before the first start, which then uploads everything.
    public var engineState: CKSyncEngine.State.Serialization?
    /// Per character number: the server's last copy (its system fields) and the settings both sides agreed on.
    public var entries: [String: Entry] = [:]
    /// While the user's deletion of the app's iCloud data pauses syncing, nothing goes up until they turn it back on
    /// (#300). The file has it only then, so it is otherwise as 1.5.0 writes it, which drops this when it saves.
    var pause: SyncPause?
    var isPaused: Bool { pause != nil }

    public struct Entry: Codable, Sendable, Equatable {
        public var systemFields: Data?
        /// The agreed settings. Their ledger isn't encoded with them (see `CharacterSettings.wealth`), so it is
        /// kept in `ancestorWealth` too; read both through `agreed`.
        public var ancestor: CharacterSettings
        /// The agreed ledger; nil in a file written before the ledger existed.
        public var ancestorWealth: CharacterWealth?

        public init(systemFields: Data?, ancestor: CharacterSettings) {
            self.systemFields = systemFields
            self.ancestor = ancestor
            ancestorWealth = ancestor.wealth
        }

        /// The settings both sides agreed on, with their ledger.
        public var agreed: CharacterSettings {
            var settings = ancestor
            settings.wealth = ancestorWealth ?? CharacterWealth()
            return settings
        }
    }

    public init() {}

    /// The engine's state is Apple's, and its bytes aren't promised across OS versions. When it doesn't decode, only
    /// it is lost: the engine then fetches everything, and each record merges with what was really agreed.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        engineState = try? container.decodeIfPresent(CKSyncEngine.State.Serialization.self, forKey: .engineState)
        entries = try container.decode([String: Entry].self, forKey: .entries)
        // A pause in words this build doesn't know is a pause all the same.
        if container.contains(.pause) { pause = (try? container.decode(SyncPause.self, forKey: .pause)) ?? .said }
    }
}

/// iCloud refused to keep a character's settings, for a reason that trying again won't fix.
public struct SettingsSyncError: Error, Equatable, LocalizedError {
    public let failure: String

    public var errorDescription: String? { "Syncing with iCloud failed: \(failure)" }
}

/// Syncing's decisions, without CloudKit's engine, so tests reach them: how a record from the server is merged in,
/// what a save leaves behind, and which record goes up.
public struct SettingsSyncCore: Sendable {
    public private(set) var ledger: SyncLedger
    /// Whether the next sign-in may be the engine meeting the account for the first time, rather than a new account.
    private var startedWithoutEngineState: Bool
    /// Characters whose record on the server this build can't read, such as a ledger saved by a newer version.
    /// Sending this device's copy would overwrite it, so they aren't sent until the app is updated.
    var unreadable: Set<String> = []

    public init(ledger: SyncLedger = SyncLedger()) {
        self.ledger = ledger
        startedWithoutEngineState = ledger.engineState == nil
    }

    /// The outcome of merging a server record: the settings to keep here, and whether they must go back up.
    public struct Merged: Equatable, Sendable {
        public let settings: CharacterSettings
        public let needsUpload: Bool
    }

    /// Merges a record another device saved, or the server's copy after a conflict, into `local`.
    public mutating func received(_ record: CKRecord, local: CharacterSettings?) -> Merged? {
        guard let content = SettingsRecord.content(of: record) else { return nil }
        let ancestor = ledger.entries[content.number]?.agreed ?? CharacterSettings()
        var remote = content.settings
        // A record saved only by an older build has no ledger: that says nothing about the ledger, so it is taken
        // as unchanged rather than as deleted.
        if !content.hasWealth { remote.wealth = ancestor.wealth }
        let merged = SettingsMerge.merge(local: local ?? ancestor, remote: remote, ancestor: ancestor)
        ledger.entries[content.number] = SyncLedger.Entry(systemFields: record.archivedSystemFields, ancestor: remote)
        return Merged(settings: merged, needsUpload: merged != content.settings)
    }

    /// The server took a save: its copy is now what both sides agree on.
    public mutating func saved(_ record: CKRecord) {
        guard let content = SettingsRecord.content(of: record) else { return }
        ledger.entries[content.number] = SyncLedger.Entry(
            systemFields: record.archivedSystemFields, ancestor: content.settings)
    }

    /// The record to save for a character, over the server's last copy when there is one.
    public func record(for number: String, settings: CharacterSettings, portraitFile: URL?) throws -> CKRecord {
        let record = ledger.entries[number]?.systemFields.flatMap(CKRecord.fromSystemFields)
            ?? CKRecord(recordType: SettingsRecord.recordType, recordID: SettingsRecord.recordID(for: number))
        try SettingsRecord.fill(record, with: settings, portraitFile: portraitFile)
        return record
    }

    /// The characters whose settings the server hasn't taken, such as edits a rejected save left behind. Settings
    /// that were never changed have nothing to send.
    public func unsynced(in settings: [String: CharacterSettings]) -> [String] {
        settings.compactMap { number, value in
            let agreed = ledger.entries[number]?.agreed ?? CharacterSettings()
            return value == agreed ? nil : number
        }
    }

    /// Whether the engine will send a failed save again by itself.
    public static func isTemporary(_ code: CKError.Code) -> Bool {
        let temporary: Set<CKError.Code> = [
            .networkFailure, .networkUnavailable, .serviceUnavailable, .requestRateLimited, .zoneBusy,
            .accountTemporarilyUnavailable, .notAuthenticated, .batchRequestFailed, .operationCancelled
        ]
        return temporary.contains(code)
    }

    /// The server doesn't hold the record (any more): the next save makes a new one.
    public mutating func forgetServerCopy(of number: String) {
        ledger.entries[number]?.systemFields = nil
    }

    /// Another iCloud account, or the app's iCloud data was deleted: nothing the server held is known now. The settings
    /// here stay, and go up again in full unless syncing is paused.
    public mutating func forgetServer() {
        let pause = ledger.pause
        ledger = SyncLedger()
        ledger.pause = pause
        unreadable = []
    }

    /// The user deleted the app's iCloud data, which must stay deleted until they say otherwise.
    mutating func pause() {
        ledger.pause = .unsaid
        forgetServer()
    }

    /// The user closed the alert about the pause.
    mutating func pauseSaid() {
        if ledger.isPaused { ledger.pause = .said }
    }

    mutating func resume() {
        ledger.pause = nil
        forgetServer()
    }

    /// What may go up of what asks to: nothing while syncing is paused, and no character whose record on the server
    /// this build can't read. Everything that goes up passes here.
    func allowed(_ upload: SyncUpload) -> SyncUpload {
        guard !ledger.isPaused else { return SyncUpload() }
        return SyncUpload(makesZone: upload.makesZone, numbers: upload.numbers.filter { !unreadable.contains($0) })
    }

    /// The engine reports a sign-in. One that started without its state knows no account, so it may report the account
    /// that was there all along: what was agreed with it stays. Any other sign-in forgets the server.
    public mutating func signedIn() {
        if startedWithoutEngineState { startedWithoutEngineState = false } else { forgetServer() }
    }

    public mutating func setEngineState(_ state: CKSyncEngine.State.Serialization) {
        ledger.engineState = state
    }
}

import CloudKit
import Foundation
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

private let number = "123456-2001"
private let other = "123456-2002"

private func settings(notes: String = "", track: Track = .normal, portrait: String = "") -> CharacterSettings {
    var value = CharacterSettings(defaultTrack: track, notes: notes)
    value.portraitFileName = portrait
    return value
}

private func record(
    _ value: CharacterSettings, for number: String = number, portrait: URL? = nil
) throws -> CKRecord {
    try SettingsSyncCore().record(for: number, settings: value, portraitFile: portrait)
}

/// A character's record whose ledger only a newer version could read.
private func unreadableRecord() throws -> CKRecord {
    let record = try record(settings(notes: "newer"))
    record["wealth"] = Data("not a ledger".utf8) as NSData
    return record
}

private func failure(_ code: CKError.Code, server: CKRecord? = nil) -> CKError {
    var details: [String: Any] = [NSLocalizedDescriptionKey: "refused \(code.rawValue)"]
    details[CKRecordChangedErrorServerRecordKey] = server
    return CKError(_nsError: NSError(domain: CKErrorDomain, code: code.rawValue, userInfo: details))
}

struct SyncMergeTests {
    @Test func onlyWhatChangedHereIsApplied() throws {
        var core = SettingsSyncCore()
        let same = settings(notes: "same")
        let outcome = core.merge(
            [try record(same), try record(settings(notes: "from iPad"), for: other)], into: [number: same])
        #expect(outcome.changes == [other: settings(notes: "from iPad")])
        #expect(outcome.uploads.isEmpty && outcome.heldBack.isEmpty)
        #expect(core.ledger.entries.keys.sorted() == [number, other])
    }

    @Test func aMergeTheServerDoesntHaveGoesBackUp() throws {
        var core = SettingsSyncCore()
        let outcome = core.merge([try record(settings(notes: "from iPad"))], into: [number: settings(track: .slow)])
        #expect(outcome.changes == [number: settings(notes: "from iPad", track: .slow)])
        #expect(outcome.uploads == [number])
    }

    /// The other records of the batch are merged all the same, and the user is told once, not at every fetch.
    @Test func aRecordThisBuildCantReadIsHeldBackOnce() throws {
        var core = SettingsSyncCore()
        let local = [number: settings(notes: "mine")]
        let first = core.merge([try unreadableRecord(), try record(settings(notes: "b"), for: other)], into: local)
        #expect(first.heldBack == [number])
        #expect(first.changes == [other: settings(notes: "b")])
        #expect(core.unreadable == [number])
        #expect(core.ledger.entries[number] == nil)
        #expect(core.merge([try unreadableRecord()], into: local) == SyncMerge())
    }

    @Test func aRecordOfAnotherKindIsPassedBy() {
        var core = SettingsSyncCore()
        let stranger = CKRecord(recordType: "Stranger", recordID: SettingsRecord.recordID(for: number))
        #expect(core.merge([stranger], into: [:]) == SyncMerge())
        #expect(core.unreadable.isEmpty)
    }
}

struct PortraitUpdateTests {
    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("sync-portraits-\(UUID().uuidString)")

    /// A file as CloudKit hands one over.
    private func asset(_ bytes: Data = Data([1, 2, 3])) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("asset-\(UUID().uuidString)")
        try bytes.write(to: file)
        return file
    }

    private func update(
        from server: CharacterSettings, portrait: URL?, local: CharacterSettings?
    ) throws -> PortraitUpdate {
        var core = SettingsSyncCore()
        let outcome = core.merge(
            [try record(server, portrait: portrait)], into: local.map { [number: $0] } ?? [:])
        return try #require(outcome.portraits.first)
    }

    @Test func anIncomingPictureIsKeptAndTheOldOneRemoved() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = PortraitStore(folder: folder.appendingPathComponent("Portraits"))
        try store.adopt(file: try asset(), as: "old.png")
        // The server agreed on the old picture, then another device chose a new one.
        var core = SettingsSyncCore()
        core.saved(try record(settings(portrait: "old.png")))
        let outcome = core.merge(
            [try record(settings(portrait: "new.png"), portrait: try asset(Data([9])))],
            into: [number: settings(portrait: "old.png")])
        try #require(outcome.portraits.first).apply(to: store)
        #expect(store.existingFile(named: "old.png") == nil)
        #expect(try Data(contentsOf: try #require(store.existingFile(named: "new.png"))) == Data([9]))
    }

    @Test func aPictureChosenHereStays() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let update = try update(
            from: settings(portrait: "theirs.png"), portrait: try asset(), local: settings(portrait: "mine.png"))
        #expect(update.name == "mine.png")
        #expect(update.incoming == nil && update.outdatedName.isEmpty)
    }

    @Test func aCharacterWithoutAPictureNeedsNothing() throws {
        let update = try update(from: settings(notes: "n"), portrait: nil, local: nil)
        #expect(update.name.isEmpty && update.incoming == nil && update.outdatedName.isEmpty)
    }
}

struct SyncSettlementTests {
    /// A core whose server copy of the character is known.
    private func core() throws -> SettingsSyncCore {
        var core = SettingsSyncCore()
        core.saved(try record(settings(notes: "agreed")))
        return core
    }

    @Test func aConflictIsMergedAndSentAgain() throws {
        var core = try core()
        let server = try record(settings(notes: "from iPad"))
        let refused = failure(.serverRecordChanged, server: server)
        let outcome = core.settle([(try record(settings(notes: "mine")), refused)])
        #expect(outcome.conflicts == [server] && outcome.resends == [number])
        #expect(!outcome.isZoneMissing && outcome.rejection.isEmpty)
        #expect(core.ledger.entries[number]?.systemFields != nil)
    }

    @Test func aMissingZoneIsMadeAndTheRecordSentAnew() throws {
        var core = try core()
        let outcome = core.settle([(try record(settings()), failure(.zoneNotFound))])
        #expect(outcome.isZoneMissing && outcome.resends == [number])
        #expect(core.ledger.entries[number]?.systemFields == nil)
        #expect(core.ledger.entries[number]?.agreed.notes == "agreed")
    }

    @Test func aMissingRecordIsSentAnew() throws {
        var core = try core()
        let outcome = core.settle([(try record(settings()), failure(.unknownItem))])
        #expect(!outcome.isZoneMissing && outcome.resends == [number])
        #expect(core.ledger.entries[number]?.systemFields == nil)
    }

    /// iCloud's answer when the user deleted the app's data in the system's settings (#300).
    @Test func aZoneTheUserDeletedIsNotMadeAgain() throws {
        var core = try core()
        let outcome = core.settle([(try record(settings()), failure(.userDeletedZone))])
        #expect(outcome == SyncSettlement(isDeletedByUser: true))
    }

    @Test func aTemporaryFailureIsLeftToTheEngine() throws {
        var core = try core()
        #expect(core.settle([(try record(settings()), failure(.networkFailure))]) == SyncSettlement())
    }

    @Test func aRejectionIsSaidAndNotSentAgain() throws {
        var core = try core()
        let outcome = core.settle([(try record(settings()), failure(.quotaExceeded))])
        #expect(outcome.rejection == failure(.quotaExceeded).localizedDescription)
        #expect(!outcome.rejection.isEmpty && outcome.resends.isEmpty)
    }
}

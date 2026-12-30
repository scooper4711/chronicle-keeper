import CloudKit
import Foundation
import Testing
@testable import ChronicleKeeperKit

/// What released versions saved (`Tests/SavedFormats/<version>/`), read with today's code, and the folder of the
/// version in `VERSION` written again by today's code. Made-up data only (`SavedFormatSample`), without Apple's own
/// data in the sync state.
///
/// Each file was written by the code of its folder's version:
/// - 1.0.0 filed a correction under the session's ID only, and had no ledger.
/// - 1.2.0 speaks for 1.3.0 and 1.4.0 too: the source of the settings, the ledger, the iCloud record and the sync
///   state is identical in all three. It speaks for 1.1.0's settings as well: that version began filing a correction
///   under both the session's key and its ID, and 1.2.0 only added the ledger, outside the settings.
/// - 1.4.0 has the account, whose format changed after 1.2.0, and a ledger with settings that are all defaults.
/// - 1.5.0-649 is what build 649 of 1.5.0 wrote, which the public beta's testers have: an account without the levels
///   learned from Warhorn (#202).
///
/// A file in the folder of a released version is never written again, and a new one comes only from that version's
/// own tag. A format change after a release fails for want of the next version's folder, and `SAVED_FORMAT_WRITE=1`
/// then makes that folder, never an older one. To write the folder of a version not yet released again, delete it
/// first.
struct SavedFormatTests {
    private typealias Sample = SavedFormatSample
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    private static let folder = root.appending(path: "Tests/SavedFormats")
    private static let character = Sample.character
    private static let gold = Sample.gold

    /// Every version that has a folder.
    private static var versions: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.path()))?.filter { !$0.hasPrefix(".") }.sorted()
            ?? []
    }

    // The exceptions are named, rather than found by looking which files are there, so a missing file fails.
    private static var withLedger: [String] { versions.filter { $0 != "1.0.0" } }
    private static var withFullSettings: [String] { versions.filter { $0 != "1.4.0" } }
    private static var withAccount: [String] { versions.filter { $0 != "1.2.0" } }

    /// The version being built, which the newest folder belongs to.
    private static var current: String {
        ((try? String(contentsOf: root.appending(path: "VERSION"), encoding: .utf8)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func settings(from version: String) throws -> CharacterSettings {
        let repository = FileCharacterRepository(folder: folder.appending(path: version))
        return try #require(try repository.loadSettings()[character])
    }

    // MARK: - The files

    /// What every version's file holds: starting funds, gold for two adventures, a Longsword sold after the second,
    /// a potion and a Replay.
    @Test(arguments: withLedger)
    func todaysCodeReadsTheLedgerAVersionWrote(_ version: String) throws {
        let wealth = try Self.settings(from: version).wealth
        #expect(wealth.startingFunds == 15 * Self.gold)
        #expect(wealth.earned == ["9001#1": 14 * Self.gold, "9002#2": 20 * Self.gold])
        #expect(wealth.purchases["sword"]?.soldAfter == "9002#2")
        #expect(wealth.purchases["potion"]?.boughtAfter == "9001#1")
        #expect(wealth.replays == ["9003#3": true])
    }

    @Test func settingsFrom100HaveAnEmptyLedger() throws {
        #expect(try Self.settings(from: "1.0.0").wealth.isEmpty)
    }

    /// Written before a choice existed: no session has one, so each keeps its default (R2.13).
    @Test(arguments: ["1.2.0", "1.4.0"])
    func anOlderLedgerHasNoCreditTimings(_ version: String) throws {
        #expect(try Self.settings(from: version).wealth.creditTimings.isEmpty)
    }

    @Test func aLedgerFrom150KeepsItsChoice() throws {
        #expect(try Self.settings(from: "1.5.0").wealth.creditTiming(of: "9005#5") == .atOnce)
    }

    /// "At once" was only ever offered at 1st level. Should the session now be reckoned above it, the stored choice
    /// doesn't turn into one the player never made (`whenPlayed`): the credit waits, as in the version that wrote it.
    @Test func anAtOnceFrom150IsNoChoiceAboveFirstLevel() throws {
        var settings = try Self.settings(from: "1.5.0")
        let credit = SessionFactory.session(
            summary: "A Pathfinder Society Scenario designed for 5th- through 8th-level characters",
            points: SessionPoints(achievementPoints: 4, gmCredits: 1, campaign: .pathfinder2),
            sessionNumber: 5, eventCode: "9005")
        #expect(credit.keyWithinCharacter == "9005#5")
        for (startingLevel, waitsForLevel) in [(1, nil), (3, 5)] {
            settings.startingLevel = startingLevel
            let progress = try #require(
                ProgressCalculator(campaign: .pathfinder2).history(of: [credit], settings: settings).first)
            #expect(progress.waitsForLevel == waitsForLevel && !progress.countsBelowLevel)
        }
    }

    @Test(arguments: withFullSettings)
    func todaysCodeReadsTheSettingsAVersionWrote(_ version: String) throws {
        try Self.expectTheSample(in: Self.settings(from: version))
    }

    @Test(arguments: withFullSettings)
    func aCorrectionIsFiledAsItsVersionDid(_ version: String) throws {
        let (id, key) = (Sample.session.id, Sample.session.keyWithinCharacter)
        #expect(Set(try Self.settings(from: version).overrides.keys) == (version == "1.0.0" ? [id] : [id, key]))
    }

    @Test(arguments: withAccount)
    func todaysCodeReadsTheAccountAVersionWrote(_ version: String) throws {
        let repository = FileCharacterRepository(folder: Self.folder.appending(path: version))
        let account = try #require(try repository.loadSnapshot())
        #expect(account.characters.map(\.number) == [Self.character])
        #expect(account.characters.first?.standing == [NamedValue(name: "Fame", value: 56)])
        #expect(account.sessions.first == Sample.session)
        #expect(account.sessions.map(\.keyWithinCharacter) == ["9001#1", "9002#2"])
        #expect(account.sessions.last?.date == nil)
        #expect(account.sessions.last?.campaign == .other("XYZ"))
        #expect(account.boons.map(\.id) == ["1/2"])
        #expect(account.covers.keys.sorted() == ["product-1"])
        #expect((account.card == nil) == (version == "1.0.0"))
        #expect(account.learnedLevels == (version == Self.current ? Sample.learnedLevels : []))
    }

    // MARK: - iCloud

    @Test(arguments: withFullSettings)
    func todaysCodeReadsTheRecordAVersionSaved(_ version: String) throws {
        let record = CKRecord(
            recordType: SettingsRecord.recordType, recordID: SettingsRecord.recordID(for: Self.character))
        let hasLedger = Self.withLedger.contains(version)
        for (field, file) in Sample.recordFiles where hasLedger || field == SettingsRecord.Field.settings {
            record[field] = try Data(contentsOf: Self.folder.appending(path: "\(version)/\(file)")) as NSData
        }
        let content = try #require(SettingsRecord.content(of: record))
        #expect(content.hasWealth == hasLedger)
        #expect(content.settings == (try Self.settings(from: version)))
    }

    @Test(arguments: withFullSettings)
    func todaysCodeReadsTheSyncStateAVersionWrote(_ version: String) throws {
        let file = Self.folder.appending(path: "\(version)/sync-state.json")
        let ledger = try JSONDecoder().decode(SyncLedger.self, from: Data(contentsOf: file))
        let entry = try #require(ledger.entries[Self.character])
        #expect(entry.agreed == (try Self.settings(from: version)))
        #expect((entry.ancestorWealth == nil) == (version == "1.0.0"))
    }

    // MARK: - Today's format

    /// Compared as parsed JSON, since the encoder's spacing isn't promised across OS versions.
    @Test func theCurrentVersionsFolderIsWhatTodaysCodeWrites() throws {
        let files = FileManager.default
        let written = files.temporaryDirectory.appending(path: "saved-format-\(UUID().uuidString)")
        defer { try? files.removeItem(at: written) }
        try Sample.write(to: written)
        let target = Self.folder.appending(path: Self.current)
        if ProcessInfo.processInfo.environment["SAVED_FORMAT_WRITE"] == "1", !files.fileExists(atPath: target.path()) {
            try Sample.write(to: target)
        }
        let missing = "Tests/SavedFormats/\(Self.current) is missing: run `SAVED_FORMAT_WRITE=1 swift test "
            + "--filter theCurrentVersionsFolderIsWhatTodaysCodeWrites` to write it with today's code"
        try #require(files.fileExists(atPath: target.path()), Comment(rawValue: missing))
        let names = try files.contentsOfDirectory(atPath: written.path()).sorted()
        #expect(try files.contentsOfDirectory(atPath: target.path()).filter { !$0.hasPrefix(".") }.sorted() == names)
        for file in names {
            let saved = try Self.parsed(target.appending(path: file))
            #expect(try Self.parsed(written.appending(path: file)) == saved, "\(file) differs from \(Self.current)")
        }
    }

    private static func parsed(_ url: URL) throws -> NSDictionary {
        try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? NSDictionary)
    }

    private static func expectTheSample(in settings: CharacterSettings) {
        #expect(settings.defaultTrack == .slow)
        #expect(settings.startingLevel == 3)
        #expect(settings.notes == Sample.notes)
        #expect(settings.portraitFileName == Sample.portrait)
        #expect(settings.characterSheetLink == Sample.sheetLink)
        #expect(settings.override(for: Sample.session) == Sample.correction)
    }
}

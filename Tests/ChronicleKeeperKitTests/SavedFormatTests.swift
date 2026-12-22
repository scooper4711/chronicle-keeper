import Foundation
import Testing
@testable import ChronicleKeeperKit

/// The ledger as released versions wrote it (`Tests/SavedFormats/<version>/`), read with today's code, and the
/// folder of the version in `VERSION` written again by today's code. 1.4.0's files were written by that tag's own
/// `FileCharacterRepository`; each later folder is written by the code of its version. Made-up data only.
/// A folder at or below the last release tag is never regenerated: a format change after a release fails for want
/// of the next version's folder, and `SAVED_FORMAT_WRITE=1` then makes that folder, never an older one.
/// To regenerate the folder of a version not yet released, delete it first.
struct SavedFormatTests {
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    private static let folder = root.appending(path: "Tests/SavedFormats")
    private static let character = "123456-2001"
    private static let gold = Money.copperPerGold

    /// Every version that has a folder.
    private static var versions: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.path()))?.filter { !$0.hasPrefix(".") }.sorted()
            ?? []
    }

    /// The version being built, which the newest folder belongs to.
    private static var current: String {
        ((try? String(contentsOf: root.appending(path: "VERSION"), encoding: .utf8)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// What every version's file holds: starting funds, gold for two adventures, a Longsword sold after the second,
    /// a potion and a Replay.
    @Test(arguments: versions)
    func todaysCodeReadsTheLedgerAVersionWrote(_ version: String) throws {
        let settings = try FileCharacterRepository(folder: Self.folder.appending(path: version)).loadSettings()
        let wealth = try #require(settings[Self.character]).wealth
        #expect(wealth.startingFunds == 15 * Self.gold)
        #expect(wealth.earned == ["9001#1": 14 * Self.gold, "9002#2": 20 * Self.gold])
        #expect(wealth.purchases["sword"]?.soldAfter == "9002#2")
        #expect(wealth.purchases["potion"]?.boughtAfter == "9001#1")
        #expect(wealth.replays == ["9003#3": true])
    }

    /// Written before a choice existed: no session has one, so each keeps its default (R2.13).
    @Test func aLedgerFrom140HasNoCreditTimings() throws {
        let settings = try FileCharacterRepository(folder: Self.folder.appending(path: "1.4.0")).loadSettings()
        #expect(try #require(settings[Self.character]).wealth.creditTimings.isEmpty)
    }

    @Test func aLedgerFrom150KeepsItsChoice() throws {
        let settings = try FileCharacterRepository(folder: Self.folder.appending(path: "1.5.0")).loadSettings()
        #expect(try #require(settings[Self.character]).wealth.creditTiming(of: "9005#5") == .atOnce)
    }

    /// Compared as parsed JSON, since the encoder's spacing isn't promised across OS versions.
    @Test func theCurrentVersionsFolderIsWhatTodaysCodeWrites() throws {
        let written = FileManager.default.temporaryDirectory.appending(path: "saved-format-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: written) }
        try FileCharacterRepository(folder: written).saveSettings([Self.character: Self.newest])
        let target = Self.folder.appending(path: Self.current)
        if ProcessInfo.processInfo.environment["SAVED_FORMAT_WRITE"] == "1",
           !FileManager.default.fileExists(atPath: target.path()) {
            try FileCharacterRepository(folder: target).saveSettings([Self.character: Self.newest])
        }
        let missing = "Tests/SavedFormats/\(Self.current) is missing: run `SAVED_FORMAT_WRITE=1 swift test "
            + "--filter SavedFormatTests` to write it with today's code"
        try #require(FileManager.default.fileExists(atPath: target.path()), Comment(rawValue: missing))
        for file in ["settings.json", "wealth.json"] {
            let saved = try Self.parsed(target.appending(path: file))
            #expect(try Self.parsed(written.appending(path: file)) == saved, "\(file) differs from \(Self.current)")
        }
    }

    private static func parsed(_ url: URL) throws -> NSDictionary {
        try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? NSDictionary)
    }

    /// 1.4.0's ledger, plus what 1.5.0 added: income, a pregen mark and a choice of when a credit applies.
    private static var newest: CharacterSettings {
        let addedAt = Date(timeIntervalSince1970: 1_780_000_000)
        var wealth = CharacterWealth(startingFunds: 15 * gold, earned: ["9001#1": 14 * gold, "9002#2": 20 * gold])
        var sword = Purchase(id: "sword", name: "Longsword", unitPrice: 1 * gold, boughtAfter: "", addedAt: addedAt)
        sword.soldAfter = "9002#2"
        wealth.add(sword)
        wealth.add(Purchase(
            id: "potion", name: "Healing Potion (Minor)", unitPrice: 4 * gold, boughtAfter: "9001#1", addedAt: addedAt))
        wealth.replays["9003#3"] = true
        wealth.earnedIncome["9002#2"] = 3 * gold
        wealth.pregenLevels["9004#4"] = 3
        wealth.setCreditTiming(.atOnce, of: "9005#5")
        var settings = CharacterSettings()
        settings.wealth = wealth
        return settings
    }
}

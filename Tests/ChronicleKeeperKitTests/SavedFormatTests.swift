import Foundation
import Testing
@testable import ChronicleKeeperKit

/// The ledger as released versions wrote it (`Tests/SavedFormats/<version>/`), read with today's code, and the
/// newest folder written again by today's code. 1.4.0's files were written by that tag's own
/// `FileCharacterRepository`; each later folder is today's, kept for the next release. Made-up data only.
struct SavedFormatTests {
    private static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().appending(path: "SavedFormats")
    private static let character = "123456-2001"
    private static let gold = Money.copperPerGold

    /// What every version's file holds: starting funds, gold for two adventures, a Longsword sold after the second,
    /// a potion and a Replay.
    @Test(arguments: ["1.4.0", "1.5.0"])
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

    @Test func theNewestFolderIsWhatTodaysCodeWrites() throws {
        let written = FileManager.default.temporaryDirectory.appending(path: "saved-format-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: written) }
        try FileCharacterRepository(folder: written).saveSettings([Self.character: Self.newest])
        if ProcessInfo.processInfo.environment["SAVED_FORMAT_WRITE"] == "1" {
            try FileCharacterRepository(folder: Self.folder.appending(path: "1.5.0"))
                .saveSettings([Self.character: Self.newest])
        }
        for file in ["settings.json", "wealth.json"] {
            let saved = try Data(contentsOf: Self.folder.appending(path: "1.5.0/\(file)"))
            #expect(try Data(contentsOf: written.appending(path: file)) == saved, "\(file) differs")
        }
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

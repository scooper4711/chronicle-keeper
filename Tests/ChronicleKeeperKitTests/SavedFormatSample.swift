import CloudKit
import Foundation
import PublishedAdventures
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// What `SavedFormatTests` saves with today's code: one character's data with something in every field. All of it is
/// made up. The older folders hold the same values, as far as their version had them.
enum SavedFormatSample {
    static let character = "123456-2001"
    static let notes = "Owes A. Player a healing potion"
    static let portrait = "portrait-1.png"
    static let sheetLink = "https://pathbuilder.example/launch.html?build=1"
    static let correction = SessionOverride(track: .slow, xp: 2)
    static let gold = Money.copperPerGold
    private static let saved = Date(timeIntervalSince1970: 1_780_000_000)

    /// Everything the app saves, in the files it uses, and the iCloud record's two JSON fields in files of their own.
    static func write(to folder: URL) throws {
        let repository = FileCharacterRepository(folder: folder)
        try repository.saveSettings([character: settings])
        try repository.saveSnapshot(account)
        try SyncLedgerFile(url: folder.appending(path: "sync-state.json")).write(syncLedger)
        let record = try SettingsSyncCore().record(for: character, settings: settings, portraitFile: nil)
        for (field, file) in recordFiles {
            guard let data = record[field] as? Data else { continue }
            try data.write(to: folder.appending(path: file))
        }
    }

    static let recordFiles = [
        SettingsRecord.Field.settings: "icloud-settings.json", SettingsRecord.Field.wealth: "icloud-wealth.json"
    ]

    static var settings: CharacterSettings {
        var settings = CharacterSettings(defaultTrack: .slow, startingLevel: 3, notes: notes)
        settings.setOverride(correction, for: session)
        settings.portraitFileName = portrait
        settings.characterSheetLink = sheetLink
        settings.wealth = wealth
        return settings
    }

    /// Apple's own data (the engine's state and the record's system fields) stays out: its bytes aren't promised
    /// across OS versions.
    private static var syncLedger: SyncLedger {
        var ledger = SyncLedger()
        ledger.entries[character] = SyncLedger.Entry(systemFields: nil, ancestor: settings)
        return ledger
    }

    /// 1.4.0's ledger, plus what 1.5.0 added: income, a pregen mark and a choice of when a credit applies,
    /// and what 1.6.0 added: a Chronicle number.
    private static var wealth: CharacterWealth {
        var wealth = CharacterWealth(startingFunds: 15 * gold, earned: ["9001#1": 14 * gold, "9002#2": 20 * gold])
        var sword = Purchase(id: "sword", name: "Longsword", unitPrice: 1 * gold, boughtAfter: "", addedAt: saved)
        sword.soldAfter = "9002#2"
        wealth.add(sword)
        wealth.add(Purchase(
            id: "potion", name: "Healing Potion (Minor)", unitPrice: 4 * gold, boughtAfter: "9001#1", addedAt: saved))
        wealth.replays["9003#3"] = true
        wealth.earnedIncome["9002#2"] = 3 * gold
        wealth.pregenLevels["9004#4"] = 3
        wealth.setCreditTiming(.atOnce, of: "9005#5")
        wealth.chronicleNumbers["9002#2"] = 7
        return wealth
    }

    private static var account: AccountSnapshot {
        let summary = CharacterSummary(
            number: character, campaign: .pathfinder2, name: "Valeria Stonebrook",
            factions: [NamedValue(name: "Envoy's Alliance", value: 12)],
            standing: [NamedValue(name: "Fame", value: 56)])
        var account = AccountSnapshot(
            characters: [summary], sessions: [session, gameMasterSession], boons: [boon], fetchedAt: saved)
        account.card = OrganizedPlayCardLink(
            title: "Organized Play", downloadURL: web("card"))
        account.covers = ["product-1": web("cover.png")]
        account.learnedLevels = learnedLevels
        return account
    }

    static let learnedLevels = [AdventureRow(campaign: "PFS2", name: "#99-01: A Made-Up Novelty", levels: 3...6)]

    static var session: PlayedSession {
        var fields = PlayedSessionFields()
        fields.date = saved
        fields.gameMaster = "A. Player"
        fields.adventure = AdventureReference(
            productID: "product-1", title: "#6-01: A Made-Up Scenario",
            summary: "A Pathfinder Society Scenario designed for 1st- through 4th-level characters")
        fields.points = SessionPoints(achievementPoints: 4, gmCredits: 0, campaign: .pathfinder2)
        fields.eventCode = "9001"
        fields.eventName = "A Made-Up Convention"
        fields.sessionNumber = 1
        fields.playerNumber = character
        fields.characterName = "Valeria Stonebrook"
        fields.faction = "Envoy's Alliance"
        fields.reputation = 4
        fields.notes = "A note"
        return PlayedSession(fields: fields)
    }

    /// A row with as little as paizo.com gives: no date and no reputation, for a campaign the app doesn't know.
    private static var gameMasterSession: PlayedSession {
        var fields = PlayedSessionFields()
        fields.points = SessionPoints(achievementPoints: 0, gmCredits: 1, campaign: .other("XYZ"))
        fields.eventCode = "9002"
        fields.sessionNumber = 2
        fields.playerNumber = "123456"
        fields.characterName = "Valeria Stonebrook"
        fields.isGameMaster = true
        return PlayedSession(fields: fields)
    }

    private static var boon: Boon {
        var fields = BoonFields()
        fields.characterName = "Valeria Stonebrook"
        fields.name = "A Made-Up Boon"
        fields.summary = "Does nothing"
        fields.quantity = 2
        fields.isConsumable = true
        fields.remainingUses = 1
        fields.downloadURL = web("boon?character=1&reward=2")
        return Boon(fields: fields)
    }

    private static func web(_ path: String) -> URL {
        URL(string: "https://paizo.example/\(path)") ?? URL(filePath: "/")
    }
}

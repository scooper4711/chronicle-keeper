import ChronicleKeeperKit
import Foundation

/// Made-up characters with every field a backup holds.
enum RecordFixture {
    static let valeria = "123456-2001"
    static let zix = "123456-7001"

    private static let summaries = [
        CharacterSummary(
            number: valeria, campaign: .pathfinder2, name: "Valeria, the \"Bold\"", factions: [], standing: []),
        CharacterSummary(number: zix, campaign: .starfinder2, name: "Zix", factions: [], standing: [])
    ]

    private static func session(
        _ title: String, number: Int, day: String, of character: CharacterSummary
    ) -> PlayedSession {
        var fields = PlayedSessionFields()
        fields.date = SheetDay.date(of: day)
        fields.adventure = AdventureReference(productID: "product \(title)", title: title, summary: "")
        fields.points = SessionPoints(achievementPoints: 4, gmCredits: 0, campaign: character.campaign)
        fields.eventCode = "1234"
        fields.sessionNumber = number
        fields.playerNumber = character.number
        fields.characterName = character.name
        fields.gameMaster = "A. Gamemaster"
        return PlayedSession(fields: fields)
    }

    static let sessions = [
        session("#6-02: The Lantern Fair", number: 1, day: "2026-10-03", of: summaries[0]),
        session("Quest #14: The Swordlord's Challenge", number: 2, day: "2026-11-14", of: summaries[0]),
        session("#6-02: The Lantern Fair", number: 3, day: "2026-12-05", of: summaries[0]),
        session("#1-02: Shards of the Glass Moon", number: 4, day: "2026-12-06", of: summaries[1])
    ]

    static func roster(_ settings: [String: CharacterSettings]) -> CharacterRoster {
        CharacterRoster(summaries: summaries, sessions: sessions, settings: settings)
    }

    static var settings: [String: CharacterSettings] { [valeria: valeriaSettings, zix: zixSettings] }

    private static var valeriaSettings: CharacterSettings {
        var settings = CharacterSettings(
            defaultTrack: .slow, startingLevel: 3, notes: "=not a formula,\nsecond line; \"quoted\"\n\n")
        settings.portraitFileName = "123456-2001-ab12cd34.png"
        settings.characterSheetLink = "https://example.com/sheet?id=1&x=2"
        settings.setOverride(SessionOverride(track: .normal, xp: 1.5), for: sessions[1])
        settings.wealth = CharacterWealth(startingFunds: 7550, earned: ["1234#1": 1370, "1234#2": 0, "99#7": 123450])
        settings.wealth.earnedIncome = ["1234#1": 200]
        settings.wealth.replays = ["1234#3": true]
        settings.wealth.pregenLevels = ["1234#2": 5]
        settings.wealth.creditTimings = ["1234#2": "whenPlayed", "1234#3": "aLaterWord"]
        settings.wealth.chronicleNumbers = ["1234#2": 7]
        settings.wealth.sheetReadings = ["1234#1": fullReading, "unreported/abc": SheetReading(source: .recognized)]
        purchases.forEach { settings.wealth.add($0) }
        return settings
    }

    private static var zixSettings: CharacterSettings {
        var settings = CharacterSettings()
        settings.wealth = CharacterWealth(earned: ["1234#4": 1120])
        settings.wealth.add(Purchase(id: "z1", name: "Laser Pistol", unitPrice: 10, boughtAfter: "1234#4",
                                     addedAt: Date(timeIntervalSince1970: 1_790_000_000)))
        return settings
    }

    private static var purchases: [Purchase] {
        let day = Date(timeIntervalSince1970: 1_790_000_000)
        var sword = Purchase(
            id: "p1", itemID: "abcDEF1234567890", name: "Longsword", level: 0, rarity: .common, unitPrice: 100,
            addedAt: day)
        sword.soldAfter = "1234#3"
        var potion = Purchase(
            id: "p2", name: "-Potion, \"odd\"", level: 3, rarity: .rare, unitPrice: 1205, quantity: 2,
            boughtAfter: "1234#1", addedAt: day.addingTimeInterval(60))
        potion.accessLink = AccessLink(
            kind: AccessLink.Kind(rawValue: "aLaterKind"), sourceID: "123456-2001/1234#1",
            sourceName: "#6-02: The Lantern Fair", characterName: "Valeria, the \"Bold\"")
        var rope = Purchase(id: "p3", name: "Rope", unitPrice: 5, addedAt: day.addingTimeInterval(120))
        rope.soldAfter = ""
        return [sword, potion, rope]
    }

    private static var fullReading: SheetReading {
        var reading = SheetReading(source: .pdfText)
        reading.code = "6-02"
        reading.playerNumber = "123456"
        reading.characterPart = "2001"
        reading.xp = 1.5
        reading.funds = 1370
        reading.eventCode = "1234"
        reading.clearedWarnings = [
            "character:2002", "adventure:6-04", "adventure:listed:6-04", "adventure:added:6-04", "xp:4.0", "funds:1370"
        ]
        reading.title = "#6-02: The Lantern Fair"
        reading.levels = LevelRange(lowest: 1, highest: 4)
        reading.playedOn = "2026-10-03"
        reading.addedAt = Date(timeIntervalSince1970: 1_790_000_000)
        reading.pendingFile = "123456-2001/abc"
        return reading
    }
}

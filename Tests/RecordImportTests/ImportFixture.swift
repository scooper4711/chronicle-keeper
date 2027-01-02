import ChronicleKeeperKit
import Foundation
import RecordImport

/// Made-up characters, sessions and items for an import.
enum ImportFixture {
    static let valeria = "123456-2001"
    static let pip = "123456-2002"
    static let zix = "123456-7001"
    /// A first edition character, for which the app keeps no ledger, named as another one.
    static let oldPip = "123456-701"
    static let now = Date(timeIntervalSince1970: 1_790_000_000)

    static let summaries = [
        summary(valeria, .pathfinder2, "Valeria Stonebrook"), summary(pip, .pathfinder2, "Pip Underbough"),
        summary(zix, .starfinder2, "Zix"), summary(oldPip, .pathfinder1, "Pip Underbough")
    ]

    static let sessions = [
        session("#6-02: The Lantern Fair", number: 1, day: "2026-10-03", of: summaries[0]),
        session("#6-05: Ashes Over Highhelm", number: 2, day: "2026-11-14", of: summaries[0]),
        session("#6-02: The Lantern Fair", number: 3, day: "2026-12-05", of: summaries[0]),
        session("Crown of the Made-Up King", number: 4, day: "2026-12-12", of: summaries[0]),
        session("#6-02: The Lantern Fair", number: 5, day: "2026-10-03", of: summaries[1]),
        session("#1-02: Shards of the Glass Moon", number: 6, day: "2026-12-06", of: summaries[2]),
        session("#3-01: The Frostfur Made-Up", number: 7, day: "2026-09-01", of: summaries[3])
    ]

    static let items = [
        item("potion1", "Healing Potion (Minor)", level: 1, price: 400),
        item("potion2", "Healing Potion (Lesser)", level: 3, price: 1200),
        item("sword", "Longsword", level: 0, price: 100),
        item("staff", "Wanderer’s Staff", level: 5, price: 15_000, rarity: .uncommon),
        item("candle", "Candle", level: 0, price: 5, batchSize: 10),
        item("ring1", "Odd Ring", level: 2, price: 3000), item("ring2", "Odd Ring", level: 4, price: 9000),
        item("pistol", "Laser Pistol", level: 0, price: 350, game: .starfinder)
    ]

    /// Valeria's second play of #6-02 counts, as a Replay covers it.
    static var settings: [String: CharacterSettings] {
        var settings = CharacterSettings()
        settings.wealth.replays = ["1234#3": true]
        return [valeria: settings]
    }

    static func record(
        _ settings: [String: CharacterSettings] = settings, sessions: [PlayedSession] = sessions
    ) -> ImportRecord {
        ImportRecord(
            summaries: summaries, sessions: sessions, settings: settings,
            items: ItemFinder(ItemPriceList(items: items)))
    }

    static func file(_ text: String, named name: String = "file.csv") -> ImportFile {
        ImportFile(name: name, data: Data(text.utf8))
    }

    static func session(
        _ title: String, number: Int, day: String?, of character: CharacterSummary
    ) -> PlayedSession {
        var fields = PlayedSessionFields()
        fields.date = day.flatMap(SheetDay.date)
        fields.adventure = AdventureReference(productID: "", title: title, summary: "")
        fields.points = SessionPoints(achievementPoints: 4, gmCredits: 0, campaign: character.campaign)
        fields.eventCode = "1234"
        fields.sessionNumber = number
        fields.playerNumber = character.number
        fields.characterName = character.name
        return PlayedSession(fields: fields)
    }

    private static func summary(_ number: String, _ campaign: Campaign, _ name: String) -> CharacterSummary {
        CharacterSummary(number: number, campaign: campaign, name: name, factions: [], standing: [])
    }

    private static func item(
        _ id: String, _ name: String, level: Int, price: Int, batchSize: Int = 1, rarity: Rarity = .common,
        game: ItemGame = .pathfinder
    ) -> PricedItem {
        PricedItem(
            id: id, game: game, name: name, level: level, price: price, batchSize: batchSize, rarity: rarity,
            source: "Made up")
    }
}

/// One import after another, as the app will write them.
struct ImportTrip {
    var record = ImportFixture.record()
    var answers = ImportAnswers()

    func preview(_ files: ImportFile...) -> ImportPreview { preview(files) }

    func preview(_ files: [ImportFile]) -> ImportPreview {
        RecordImport.preview(of: files, into: record, answers: answers, now: ImportFixture.now)
    }

    @discardableResult
    mutating func write(_ files: ImportFile...) -> ImportPreview {
        let preview = preview(files)
        for change in preview.changes {
            change.apply(to: &record.settings[change.character, default: CharacterSettings()])
        }
        return preview
    }

    mutating func answer(_ line: Int, of file: ImportFile, _ change: (inout LineAnswer) -> Void) {
        change(&answers.files[file.id, default: ImportFileAnswers()].lines[line, default: LineAnswer()])
    }

    func wealth(_ character: String = ImportFixture.valeria) -> CharacterWealth {
        record.settings[character]?.wealth ?? CharacterWealth()
    }
}

extension ImportPreview {
    func line(_ number: Int) -> LineReport? { lines.first { $0.line == number } }
    var outcomes: [LineOutcome] { lines.map(\.outcome) }
    var added: [Purchase] { changes.flatMap(\.added) }
}

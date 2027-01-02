import ChronicleKeeperKit
import PublishedAdventures

/// What the app has: the account's characters and sessions, what the player told about them, and the item list.
public struct ImportRecord: Sendable {
    public let summaries: [CharacterSummary]
    public let sessions: [PlayedSession]
    public var settings: [String: CharacterSettings]
    public let table: LevelTable
    public let items: ItemFinder

    public init(
        summaries: [CharacterSummary], sessions: [PlayedSession], settings: [String: CharacterSettings],
        items: ItemFinder, table: LevelTable = .bundled
    ) {
        self.summaries = summaries
        self.sessions = sessions
        self.settings = settings
        self.items = items
        self.table = table
    }

    /// The characters as the app shows them, with their sessions in order and numbered.
    var roster: CharacterRoster {
        CharacterRoster(summaries: summaries, sessions: sessions, settings: settings, table: table)
    }
}

/// A line with what the player answered to it.
struct AskedLine<Row> {
    let file: String
    let number: Int
    let row: Row
    let answer: LineAnswer
    let characters: [String: String]

    /// The ID of what the line adds.
    var ownID: String { ImportFile.id(ofLine: number, in: file) }

    func report(_ text: String, outcome: LineOutcome) -> LineReport {
        LineReport(file: file, line: number, text: text, outcome: outcome)
    }
}

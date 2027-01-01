import ChronicleKeeperKit
import Foundation

/// characters.csv: what the player told the app about each character.
public enum CharactersFile {
    public static let name = "characters.csv"

    enum Heading: String, CaseIterable {
        case character = "Character", name = "Name", startingLevel = "Starting Level", track = "Track"
        case startingGold = "Starting Gold", sheetLink = "Sheet Link", notes = "Notes", portrait = "Portrait"
    }

    public static var headings: [String] { Heading.allCases.map(\.rawValue) }

    public struct Row: Hashable, Sendable {
        public let number: Int
        public let character: Cell<String>
        public let name: Cell<String>
        public let startingLevel: Cell<Int>
        public let track: Cell<Track>
        /// Empty for the campaign's own amount.
        public let startingGold: Cell<Amount>
        public let sheetLink: Cell<String>
        public let notes: Cell<String>
        public let portrait: Cell<String>
    }

    public static func data(of characters: [CharacterRecord]) -> Data {
        CSVText.data(of: [headings] + characters.map { character in
            let cells = cells(of: character)
            return Heading.allCases.map { cells[$0] ?? "" }
        })
    }

    public static func rows(in table: CSVTable, answers: FileAnswers = FileAnswers()) -> [Row] {
        let numbers = [Heading.startingLevel, .startingGold].map(\.rawValue)
        let parser = CellParser(table: table, numbers: numbers, days: [], answers: answers)
        return table.lines.map { Row(line: $0, parser: parser) }
    }

    private static func cells(of character: CharacterRecord) -> [Heading: String] {
        let settings = character.settings
        let funds = settings.wealth.startingFunds.map { Amount(copper: $0, in: character.currency).description }
        return [
            .character: character.id, .name: FormulaGuard.guarded(character.name),
            .startingLevel: String(settings.startingLevel), .track: settings.defaultTrack.displayName,
            .startingGold: funds ?? "", .sheetLink: FormulaGuard.guarded(settings.characterSheetLink),
            .notes: FormulaGuard.guarded(settings.notes), .portrait: settings.portraitFileName
        ]
    }
}

extension CharactersFile.Row {
    fileprivate init(line: CSVTable.Line, parser: CellParser) {
        func text(_ heading: CharactersFile.Heading) -> Cell<String> { parser.text(heading.rawValue, in: line) }
        number = line.number
        character = text(.character)
        name = text(.name)
        startingLevel = parser.whole(CharactersFile.Heading.startingLevel.rawValue, in: line)
        track = parser.word(CharactersFile.Heading.track.rawValue, in: line, as: Track.self)
        startingGold = parser.amount(CharactersFile.Heading.startingGold.rawValue, in: line)
        sheetLink = text(.sheetLink)
        notes = parser.exactText(CharactersFile.Heading.notes.rawValue, in: line)
        portrait = parser.fileName(CharactersFile.Heading.portrait.rawValue, in: line, parts: 1)
    }

    /// Settles what the player told about a character the app has: what the backup says wins, empty or not. The
    /// portrait isn't settled here, as its file has to be there first.
    public func restore(to settings: inout CharacterSettings, in currency: Currency) {
        startingLevel.settle { settings.startingLevel = $0 ?? 1 }
        track.settle { settings.defaultTrack = $0 ?? .normal }
        startingGold.map { $0.copper(in: currency) }.settle { settings.wealth.startingFunds = $0 }
        sheetLink.settle { settings.characterSheetLink = $0 ?? "" }
        notes.settle { settings.notes = $0 ?? "" }
    }
}

extension CharacterRecord {
    /// What the character's purchases are paid in.
    var currency: Currency { CampaignRules(campaign: campaign).currency }
}

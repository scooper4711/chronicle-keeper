import ChronicleKeeperKit
import Foundation

/// sheets.csv: what was read from each chronicle sheet, and the warnings the player cleared. Only the app writes it.
public enum SheetsFile {
    public static let name = "sheets.csv"
    /// Between the cleared warnings of one sheet. Their own text has colons and dashes, never this.
    private static let listSeparator = " | "

    enum Heading: String, CaseIterable {
        case character = "Character", sessionID = "Session ID", scenario = "Scenario"
        case playerNumber = "Player Number", characterPart = "Character Part", xp = "XP", gold = "Gold"
        case eventCode = "Event Code", source = "Source", clearedWarnings = "Cleared Warnings", title = "Title"
        case levels = "Levels", playedOn = "Played On", added = "Added", file = "File"
    }

    public static var headings: [String] { Heading.allCases.map(\.rawValue) }

    public struct Row: Hashable, Sendable {
        public let number: Int
        public let character: Cell<String>
        public let sessionID: Cell<String>
        public let scenario: Cell<String>
        public let playerNumber: Cell<String>
        public let characterPart: Cell<String>
        public let xp: Cell<Decimal>
        public let gold: Cell<Amount>
        public let eventCode: Cell<String>
        /// A `SheetReading.Source`'s raw value, or a word this version doesn't know.
        public let source: Cell<String>
        public let clearedWarnings: Cell<Set<String>>
        public let title: Cell<String>
        public let levels: Cell<LevelRange>
        public let playedOn: Cell<CalendarDay>
        public let added: Cell<Date>
        /// "123456-2001/<id>", and nothing that leads anywhere else.
        public let file: Cell<String>
    }

    public static func data(of characters: [CharacterRecord]) -> Data {
        CSVText.data(of: [headings] + characters.flatMap(rows))
    }

    public static func rows(in table: CSVTable, answers: FileAnswers = FileAnswers()) -> [Row] {
        let parser = CellParser(
            table: table, numbers: [Heading.xp, .gold].map(\.rawValue), days: [Heading.playedOn.rawValue],
            answers: answers)
        return table.lines.map { Row(line: $0, parser: parser) }
    }

    private static func rows(of character: CharacterRecord) -> [[String]] {
        let readings = character.settings.wealth.sheetReadings.sorted { $0.key < $1.key }
        return readings.map { key, reading in
            let cells = cells(of: reading, key: key, character: character)
            return Heading.allCases.map { cells[$0] ?? "" }
        }
    }

    private static func cells(of reading: SheetReading, key: String, character: CharacterRecord) -> [Heading: String] {
        [
            .character: character.id, .sessionID: key,
            .scenario: reading.code.map(ScenarioText.text) ?? "", .playerNumber: reading.playerNumber ?? "",
            .characterPart: reading.characterPart ?? "", .xp: reading.xp.map(DecimalText.text) ?? "",
            .gold: reading.funds.map { Amount(copper: $0, in: character.currency).description } ?? "",
            .eventCode: reading.eventCode ?? "", .source: reading.source.rawValue,
            .clearedWarnings: reading.clearedWarnings.sorted().joined(separator: listSeparator),
            .title: reading.title ?? "",
            // "1-4" would be a day in January to a spreadsheet.
            .levels: reading.levels.map { "\($0.lowest) to \($0.highest)" } ?? "",
            .playedOn: reading.playedOn ?? "", .added: reading.addedAt.map(MomentText.text) ?? "",
            .file: reading.pendingFile ?? ""
        ]
    }

    /// "1 to 4", or "1-4" as people write it.
    fileprivate static func levels(in text: String) -> LevelRange? {
        guard let match = text.wholeMatch(of: /(\d+)\s*(?:to|-|–)\s*(\d+)/),
              let lowest = Int(match.1), let highest = Int(match.2), lowest <= highest,
              Limits.characterLevel.contains(lowest), Limits.characterLevel.contains(highest) else { return nil }
        return LevelRange(lowest: lowest, highest: highest)
    }

    fileprivate static func warnings(in text: String) -> Set<String> {
        Set(text.split(separator: listSeparator).map(String.init))
    }
}

extension SheetsFile.Row {
    fileprivate init(line: CSVTable.Line, parser: CellParser) {
        func text(_ heading: SheetsFile.Heading) -> Cell<String> { parser.text(heading.rawValue, in: line) }
        number = line.number
        character = text(.character)
        sessionID = text(.sessionID)
        scenario = text(.scenario).map(ScenarioText.code)
        playerNumber = text(.playerNumber)
        characterPart = text(.characterPart)
        xp = parser.number(SheetsFile.Heading.xp.rawValue, in: line, within: Limits.xp)
        gold = parser.amount(SheetsFile.Heading.gold.rawValue, in: line)
        eventCode = text(.eventCode)
        source = text(.source)
        clearedWarnings = text(.clearedWarnings).map(SheetsFile.warnings)
        title = text(.title)
        levels = text(.levels).map(SheetsFile.levels)
        playedOn = parser.day(SheetsFile.Heading.playedOn.rawValue, in: line)
        added = parser.moment(SheetsFile.Heading.added.rawValue, in: line)
        file = parser.fileName(SheetsFile.Heading.file.rawValue, in: line, parts: 2)
    }

    /// The reading as the backup has it. `existing` is the app's reading of the same session, whose values stay where
    /// the file has no column for them. Nil when something in the line can't be read, so that it has to wait: an
    /// unreported sheet without its scenario would never find its session.
    public func restored(over existing: SheetReading?, in currency: Currency) -> SheetReading? {
        let funds = gold.map { $0.copper(in: currency) }
        guard isReadable, funds.isReadable else { return nil }
        var reading = existing ?? SheetReading(source: .recognized)
        scenario.settle { reading.code = $0 }
        playerNumber.settle { reading.playerNumber = $0 }
        characterPart.settle { reading.characterPart = $0 }
        xp.settle { reading.xp = $0.map(DecimalText.double) }
        funds.settle { reading.funds = $0 }
        eventCode.settle { reading.eventCode = $0 }
        // A source this version doesn't know counts as the one that needs checking, as in the app's own files.
        source.settle { reading.source = $0.flatMap(SheetReading.Source.init) ?? .recognized }
        clearedWarnings.settle { reading.clearedWarnings = $0 ?? [] }
        title.settle { reading.title = $0 }
        levels.settle { reading.levels = $0 }
        playedOn.settle { reading.playedOn = $0?.text }
        added.settle { reading.addedAt = $0 }
        file.settle { reading.pendingFile = $0 }
        return reading
    }

    private var isReadable: Bool {
        scenario.isReadable && xp.isReadable && gold.isReadable && levels.isReadable && playedOn.isReadable
            && added.isReadable && file.isReadable
    }
}

/// XP to text and back: 4, 1.5.
enum DecimalText {
    static func text(of number: Double) -> String {
        number == number.rounded() ? String(format: "%.0f", number) : "\(number)"
    }

    static func double(of number: Decimal) -> Double { NSDecimalNumber(decimal: number).doubleValue }
}

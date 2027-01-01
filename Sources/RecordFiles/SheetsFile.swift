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
        public let gold: Cell<Amount>
        /// Everything that was read but the gold, whose currency is its character's.
        let reading: SheetReading

        public func reading(in currency: Currency) -> SheetReading {
            var reading = reading
            reading.funds = gold.value?.copper(in: currency)
            return reading
        }
    }

    public static func data(of characters: [CharacterRecord]) -> Data {
        CSVText.data(of: [headings] + characters.flatMap { character in
            character.settings.wealth.sheetReadings.sorted { $0.key < $1.key }.map { key, reading in
                let cells = cells(of: reading, key: key, character: character)
                return Heading.allCases.map { cells[$0] ?? "" }
            }
        })
    }

    public static func rows(in table: CSVTable, answers: FileAnswers = FileAnswers()) -> [Row] {
        let parser = CellParser(
            table: table, numbers: [Heading.xp, .gold].map(\.rawValue), days: [Heading.playedOn.rawValue],
            answers: answers)
        return table.lines.map { line in
            Row(
                number: line.number, character: parser.text(Heading.character.rawValue, in: line),
                sessionID: parser.text(Heading.sessionID.rawValue, in: line),
                gold: parser.amount(Heading.gold.rawValue, in: line), reading: reading(in: line, parser: parser))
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
            .title: FormulaGuard.guarded(reading.title ?? ""),
            // "1-4" would be a day in January to a spreadsheet.
            .levels: reading.levels.map { "\($0.lowest) to \($0.highest)" } ?? "",
            .playedOn: reading.playedOn ?? "", .added: reading.addedAt.map(MomentText.text) ?? "",
            .file: reading.pendingFile ?? ""
        ]
    }

    private static func reading(in line: CSVTable.Line, parser: CellParser) -> SheetReading {
        func text(_ heading: Heading) -> String? { parser.text(heading.rawValue, in: line).value }
        // A source this version doesn't know counts as the one that needs checking, as in the app's own files.
        var reading = SheetReading(source: text(.source).flatMap(SheetReading.Source.init) ?? .recognized)
        reading.code = text(.scenario).flatMap(ScenarioText.code)
        reading.playerNumber = text(.playerNumber)
        reading.characterPart = text(.characterPart)
        reading.xp = parser.number(Heading.xp.rawValue, in: line).value.map(DecimalText.double)
        reading.eventCode = text(.eventCode)
        reading.clearedWarnings = Set((text(.clearedWarnings) ?? "").split(separator: listSeparator).map(String.init))
        reading.title = text(.title)
        reading.levels = text(.levels)?.wholeMatch(of: /(\d+)\s*(?:to|-|–)\s*(\d+)/).flatMap { match in
            guard let lowest = Int(match.1), let highest = Int(match.2) else { return nil }
            return LevelRange(lowest: lowest, highest: highest)
        }
        reading.playedOn = parser.day(Heading.playedOn.rawValue, in: line).value?.text
        reading.addedAt = parser.moment(Heading.added.rawValue, in: line).value
        reading.pendingFile = text(.file)
        return reading
    }
}

/// XP to text and back: 4, 1.5.
enum DecimalText {
    static func text(of number: Double) -> String {
        number == number.rounded() ? String(format: "%.0f", number) : "\(number)"
    }

    static func double(of number: Decimal) -> Double { NSDecimalNumber(decimal: number).doubleValue }
}

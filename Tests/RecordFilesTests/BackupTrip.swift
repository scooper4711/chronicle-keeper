import ChronicleKeeperKit
import Foundation
import RecordFiles
import Testing

/// Writes a backup's files, sends them through a spreadsheet, and reads them back.
enum BackupTrip {
    typealias Files = [String: Data]

    static func files(of roster: CharacterRoster) -> Files {
        [
            CharactersFile.name: CharactersFile.data(of: roster.characters),
            SessionsFile.name: SessionsFile.data(of: roster.characters),
            PurchasesFile.name: PurchasesFile.data(of: roster.characters),
            SheetsFile.name: SheetsFile.data(of: roster.characters)
        ]
    }

    /// The settings that the files alone give for characters the player has added nothing to, or on top of `settings`.
    static func restored(
        _ files: Files, to settings: [String: CharacterSettings] = [:]
    ) throws -> [String: CharacterSettings] {
        var settings = settings
        func change(_ character: Cell<String>, _ body: (inout CharacterSettings, Currency) -> Void) throws {
            let id = try #require(character.value)
            body(&settings[id, default: CharacterSettings()], id == RecordFixture.zix ? Currency.credits : .gold)
        }
        for row in CharactersFile.rows(in: try table(CharactersFile.name, of: files)) {
            try change(row.character) {
                row.restore(to: &$0, in: $1)
                $0.portraitFileName = row.portrait.value ?? ""
            }
        }
        for row in SessionsFile.rows(in: try table(SessionsFile.name, of: files)) {
            let key = try #require(row.sessionID.value)
            let session = RecordFixture.sessions.first { $0.keyWithinCharacter == key }
            try change(row.character) { row.restore(to: &$0, key: key, session: session, in: $1) }
        }
        for row in PurchasesFile.rows(in: try table(PurchasesFile.name, of: files)) {
            let id = try #require(row.purchaseID.value)
            try change(row.character) { settings, currency in
                settings.wealth.purchases[id] = row.restored(over: settings.wealth.purchases[id], in: currency)
            }
        }
        for row in SheetsFile.rows(in: try table(SheetsFile.name, of: files)) {
            let key = try #require(row.sessionID.value)
            try change(row.character) { settings, currency in
                settings.wealth.sheetReadings[key] = row.restored(
                    over: settings.wealth.sheetReadings[key], in: currency)
            }
        }
        return settings
    }

    private static func table(_ name: String, of files: Files) throws -> CSVTable {
        try CSVTable(data: try #require(files[name]))
    }

    /// As a spreadsheet in a country with decimal commas saves them: semicolons, and the apostrophes before a formula
    /// taken for its own.
    static func throughASpreadsheet(_ files: Files) throws -> Files {
        let numbers = ["Price", "Gold", "Earned Income", "Starting Gold", "XP"]
        return try files.mapValues { data in
            let rows = try CSVText.rows(in: data).map(\.cells)
            let isNumber = rows[0].map(numbers.contains)
            let changed = rows.map { cells in
                zip(cells, isNumber).map { cell, isNumber in
                    let text = isNumber ? cell.replacingOccurrences(of: ".", with: ",") : cell
                    return text.hasPrefix("'") ? String(text.dropFirst()) : text
                }
            }
            let quoted = changed.map { $0.map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" } }
            return Data(quoted.map { $0.joined(separator: ";") }.joined(separator: "\n").utf8)
        }
    }
}

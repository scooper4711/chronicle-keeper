import ChronicleKeeperKit
import Foundation
import RecordFiles
import Testing
import ZipFiles

/// Keeps `Tests/RecordFileSamples`, which Chronicle Keeper for Android reads too, in step with the format. A change
/// here means that files people have saved read differently. When it is meant, write the samples again with
/// `RECORD_SAMPLES_WRITE=1 swift test --filter SharedSampleTests` and look at the difference.
@Suite(.serialized) struct SharedSampleTests {
    private static let isWriting = ProcessInfo.processInfo.environment["RECORD_SAMPLES_WRITE"] != nil
    private static let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "RecordFileSamples")

    /// What a character's files hold once they are read, in the form the app saves it.
    private struct Expected: Codable {
        let settings: CharacterSettings
        let wealth: CharacterWealth
    }

    private static func check(_ data: Data, against path: String) throws {
        let file = folder.appending(path: path)
        if isWriting {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file)
        }
        #expect(try Data(contentsOf: file) == data, "\(path) has changed")
    }

    private static func json(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(value) + Data("\n".utf8)
    }

    @Test func aBackupIsWrittenAsTheSampleShows() throws {
        let files = BackupTrip.files(of: RecordFixture.roster(RecordFixture.settings))
        for (name, data) in files { try Self.check(data, against: "backup/\(name)") }
        for (name, data) in try BackupTrip.throughASpreadsheet(files) {
            try Self.check(data, against: "through-a-spreadsheet/\(name)")
        }
        let counts = BackupFile.Counts(characters: 2, sessions: 6, purchases: 4, files: 5)
        let about = BackupFile(version: "1.6.0", saved: Date(timeIntervalSince1970: 1_790_000_000), counts: counts)
        try Self.check(about.data, against: "backup/\(BackupFile.name)")
        let expected = RecordFixture.settings.mapValues { Expected(settings: $0, wealth: $0.wealth) }
        try Self.check(Self.json(expected), against: "expected.json")
    }

    @Test(arguments: ["backup", "through-a-spreadsheet"])
    func bothSamplesAreReadAsTheSame(name: String) throws {
        let names = [CharactersFile.name, SessionsFile.name, PurchasesFile.name, SheetsFile.name]
        let files = try Dictionary(uniqueKeysWithValues: names.map { file in
            (file, try Data(contentsOf: Self.folder.appending(path: "\(name)/\(file)")))
        })
        #expect(try BackupTrip.restored(files) == RecordFixture.settings)
    }

    /// The archive's bytes differ each time, as it holds the time it was made. What is in it doesn't.
    @Test func theArchiveHoldsTheTablesAndTheFilesInTheirFolders() throws {
        let pdf = Data("%PDF-1.4 made up".utf8)
        var contents = [
            "Chronicles/123456-2001/1234#1.pdf": pdf, "Chronicles/Pending/123456-2001/abc.pdf": pdf,
            "Chronicles/123456-2001/Character Sheet/Valeria.pdf": pdf, "Boons/Zix/Made-up Boon.pdf": pdf,
            "Portraits/123456-2001-ab12cd34.png": Data("made up".utf8)
        ]
        for name in [BackupFile.name, CharactersFile.name, SessionsFile.name, PurchasesFile.name, SheetsFile.name] {
            contents[name] = try Data(contentsOf: Self.folder.appending(path: "backup/\(name)"))
        }
        let archive = Self.folder.appending(path: "backup.zip")
        if Self.isWriting {
            try? FileManager.default.removeItem(at: archive)
            let items = contents.sorted { $0.key < $1.key }
            try ZipWriter.write(items.map { .init(path: $0.key, contents: .data($0.value)) }, to: archive)
        }
        let unpacked = FileManager.default.temporaryDirectory.appending(path: "sample-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: unpacked) }
        try ZipReader(limits: .init(entries: 20, bytesPerFile: 100_000, bytesInAll: 200_000))
            .unpack(archive, to: unpacked)
        for (path, data) in contents { #expect(try Data(contentsOf: unpacked.appending(path: path)) == data) }
    }

    /// Lines as players write them, also ones that can't be read.
    @Test func aHandMadeFileIsReadAsTheSampleShows() throws {
        let data = try Data(contentsOf: Self.folder.appending(path: "by-hand/purchases.csv"))
        let rows = PurchasesFile.rows(in: try CSVTable(data: data)).map { row in
            [
                "row": String(row.number), "character": Self.text(of: row.character), "item": Self.text(of: row.item),
                "price": Self.text(of: row.price), "quantity": Self.text(of: row.quantity),
                "boughtAfter": Self.text(of: row.boughtAfter), "soldAfter": Self.text(of: row.soldAfter),
                "level": Self.text(of: row.level)
            ]
        }
        try Self.check(Self.json(rows), against: "by-hand/purchases-expected.json")
    }

    private static func text<Value>(of cell: Cell<Value>) -> String {
        switch cell {
        case .missing: "missing"
        case .empty: "empty"
        case .ambiguous(let text): "ambiguous: \(text)"
        case .unreadable(let text): "unreadable: \(text)"
        case .value(let value): (value as? LedgerPlace).map(text(of:)) ?? "value: \(value)"
        }
    }

    private static func text(of place: LedgerPlace) -> String {
        switch place {
        case .start: "start"
        case .chronicle(let number): "chronicle: \(number)"
        case .adventure(let code): "adventure: \(code)"
        case .day(let day): "day: \(day.text)"
        }
    }
}

import ChronicleKeeperKit
import Foundation
import RecordImport
import Testing

/// Keeps `Tests/RecordFileSamples/import`, which Chronicle Keeper for Android reads too, in step with the import. Each
/// folder in `cases` is one import into the record of `record.json`. To write what comes out of them again, run
/// `RECORD_SAMPLES_WRITE=1 swift test --filter SharedImportTests` and look at the difference.
@Suite(.serialized) struct SharedImportTests {
    private static let isWriting = ProcessInfo.processInfo.environment["RECORD_SAMPLES_WRITE"] != nil
    private static let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "RecordFileSamples/import")
    private static let cases = [
        "answers", "long-texts", "purchase-ids", "purchases", "sessions", "together", "unclear-files"
    ]

    private struct Kept: Codable {
        let settings: CharacterSettings
        let wealth: CharacterWealth
    }

    private struct Given: Codable {
        let now: Date
        let summaries: [CharacterSummary]
        let sessions: [PlayedSession]
        let items: [PricedItem]
        let kept: [String: Kept]
    }

    private struct Outcome: Encodable {
        let files: [FileReport]
        let lines: [LineReport]
        let numbers: [CountedNumbers]
    }

    /// What the app has before each case: a purchase typed by hand, the gold of one session and a Replay.
    private static var record: ImportRecord {
        var settings = ImportFixture.settings
        settings[ImportFixture.valeria]?.wealth.earned = ["1234#2": 500]
        settings[ImportFixture.valeria]?.wealth.chronicleNumbers = ["1234#4": 8]
        settings[ImportFixture.valeria]?.wealth.add(Purchase(
            id: "typed", itemID: "potion1", name: "Healing Potion (Minor)", level: 1, unitPrice: 400,
            boughtAfter: "1234#1", addedAt: ImportFixture.now))
        return ImportFixture.record(settings)
    }

    @Test func theRecordIsWhatTheSampleShows() throws {
        let given = Given(
            now: ImportFixture.now, summaries: ImportFixture.summaries, sessions: ImportFixture.sessions,
            items: ImportFixture.items, kept: Self.kept(Self.record.settings))
        try Self.check(JSONSerialization.jsonObject(with: Self.encoder.encode(given)), against: "record.json")
    }

    @Test(arguments: cases) func aCaseGivesWhatTheSampleShows(name: String) throws {
        let folder = Self.folder.appending(path: "cases/\(name)")
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
            .filter { $0.hasSuffix(".csv") }
            .map { ImportFile(name: $0, data: try Data(contentsOf: folder.appending(path: $0))) }
        var record = Self.record
        let preview = RecordImport.preview(
            of: files, into: record, answers: try Self.answers(in: folder, for: files), now: ImportFixture.now)
        for change in preview.changes {
            change.apply(to: &record.settings[change.character, default: CharacterSettings()])
        }
        let outcome = Outcome(files: preview.files, lines: preview.lines, numbers: preview.numbers)
        let expected = [
            "preview": Self.plain(try JSONSerialization.jsonObject(with: Self.encoder.encode(outcome))),
            "afterward": try JSONSerialization.jsonObject(with: Self.encoder.encode(Self.kept(record.settings)))
        ]
        try Self.check(expected, against: "cases/\(name)/expected.json")
    }

    /// The sample names a file where the app has its ID.
    private static func answers(in folder: URL, for files: [ImportFile]) throws -> ImportAnswers {
        let file = folder.appending(path: "answers.json")
        guard FileManager.default.fileExists(atPath: file.path) else { return ImportAnswers() }
        var answers = try JSONDecoder().decode(ImportAnswers.self, from: Data(contentsOf: file))
        let ids = Dictionary(uniqueKeysWithValues: files.map { ($0.name, $0.id) })
        answers.files = Dictionary(uniqueKeysWithValues: answers.files.map { (ids[$0.key] ?? $0.key, $0.value) })
        return answers
    }

    private static func kept(_ settings: [String: CharacterSettings]) -> [String: Kept] {
        settings.mapValues { Kept(settings: $0, wealth: $0.wealth) }
    }

    /// Without the marks of Swift's own coding: {"waits": {"_0": {"needsPrice": {}}}} is {"waits": "needsPrice"}.
    private static func plain(_ value: Any) -> Any {
        if let list = value as? [Any] { return list.map(plain) }
        guard let object = value as? [String: Any] else { return value }
        if object.count == 1, let (key, inner) = object.first {
            if (inner as? [String: Any])?.isEmpty == true { return key }
            if key == "_0" { return plain(inner) }
        }
        return object.mapValues(plain)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func check(_ value: Any, against path: String) throws {
        let data = try JSONSerialization.data(
            withJSONObject: value, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) + Data("\n".utf8)
        let file = folder.appending(path: path)
        if isWriting { try data.write(to: file) }
        #expect(try Data(contentsOf: file) == data, "\(path) has changed")
    }
}

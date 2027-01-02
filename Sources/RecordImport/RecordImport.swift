import ChronicleKeeperKit
import Foundation
import RecordFiles

/// The import of a player's own files (#310).
public enum RecordImport {
    /// What the files would change. It reads nothing and writes nothing else: the same files, record, answers and time
    /// always give the same preview, and with it the same values to write.
    public static func preview(
        of files: [ImportFile], into record: ImportRecord, answers: ImportAnswers = ImportAnswers(), now: Date
    ) -> ImportPreview {
        var preview = ImportPreview()
        preview.refusal = ImportLimits.refusal(ofSizes: files.map { ($0.name, $0.data.count) })
        guard preview.refusal == nil else { return preview }
        // Whole seconds, so that a date reads back equal from every file and record it is saved in.
        let now = Date(timeIntervalSince1970: now.timeIntervalSince1970.rounded(.down))
        let read = readFiles(files, answers: answers)
        var reckoning = Reckoning(record)
        for file in read where !file.sessions.isEmpty {
            let step = SessionImport(file.asked(file.sessions, number: \.number), into: reckoning.record, now: now)
            reckoning.add(step.changes, reports: step.reports)
        }
        for file in read where !file.purchases.isEmpty {
            let step = PurchaseImport(
                file.asked(file.purchases, number: \.number), into: reckoning.record, confirmed: answers.numbers,
                now: now)
            reckoning.add(step.changes, reports: step.reports, numbers: step.numbers)
        }
        preview.files = read.map(\.report)
        preview.lines = inOrder(reckoning.reports, files: files)
        let characters = record.summaries.map(\.number)
        preview.numbers = characters.compactMap { reckoning.numbers[$0] }
        preview.changes = characters.compactMap { reckoning.changes[$0] }
        return preview
    }

    private static func readFiles(_ files: [ImportFile], answers: ImportAnswers) -> [ReadFile] {
        var names: [String: String] = [:]
        return files.map { file in
            if let first = names[file.id] { return ReadFile(file, sameAs: first) }
            names[file.id] = file.name
            return ReadFile(file, answers: answers.files[file.id] ?? ImportFileAnswers())
        }
    }

    private static func inOrder(_ reports: [LineReport], files: [ImportFile]) -> [LineReport] {
        let places = Dictionary(files.enumerated().map { ($1.id, $0) }) { first, _ in first }
        return reports.sorted { (places[$0.file] ?? 0, $0.line) < (places[$1.file] ?? 0, $1.line) }
    }
}

/// What has come together so far. Each file is taken into the record before the next one is looked at, the sessions
/// before the purchases. So two files chosen together give the same as one after the other, and a newer copy of a file
/// beside the old one doubles nothing.
private struct Reckoning {
    private(set) var record: ImportRecord
    private(set) var reports: [LineReport] = []
    private(set) var changes: [String: CharacterChange] = [:]
    private(set) var numbers: [String: CountedNumbers] = [:]

    init(_ record: ImportRecord) {
        self.record = record
    }

    mutating func add(_ changes: [CharacterChange], reports: [LineReport], numbers: [CountedNumbers] = []) {
        self.reports += reports
        for change in changes {
            change.apply(to: &record.settings[change.character, default: CharacterSettings()])
            self.changes[change.character] = self.changes[change.character]?.followed(by: change) ?? change
        }
        for asked in numbers {
            self.numbers[asked.character] = self.numbers[asked.character]?.followed(by: asked) ?? asked
        }
    }
}

private extension ReadFile {
    func asked<Row>(_ rows: [Row], number: (Row) -> Int) -> [AskedLine<Row>] {
        rows.map { row in
            AskedLine(
                file: report.id, number: number(row), row: row, answer: answers.lines[number(row)] ?? LineAnswer(),
                characters: answers.characters)
        }
    }
}

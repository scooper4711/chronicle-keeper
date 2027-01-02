import RecordFiles

/// What a file is, by its headings alone: people rename files.
public enum FileKind: String, CaseIterable, Hashable, Codable, Sendable {
    case purchases, sessions, characters, sheets, backup

    /// The kinds the headings fit. The two that only the app writes have columns no other has.
    static func fitting(_ table: CSVTable) -> [FileKind] {
        if table.has("Cleared Warnings") || table.has("Character Part") { return [.sheets] }
        if table.has("Format"), table.has("App") { return [.backup] }
        return [.purchases, .sessions, .characters].filter { $0.marks.contains(where: table.has) }
    }

    /// The headings that only this kind has, one of which is enough.
    private var marks: [String] {
        switch self {
        case .purchases: [PurchasesFile.Heading.item.rawValue]
        case .sessions: [SessionsFile.Heading.date, .scenario].map(\.rawValue)
        case .characters: ["Starting Level", "Starting Gold", "Sheet Link", "Portrait"]
        case .sheets, .backup: []
        }
    }

    /// The columns without which no line can be read.
    private var needed: [String] {
        switch self {
        case .purchases: [PurchasesFile.Heading.character, .item].map(\.rawValue)
        case .sessions: [SessionsFile.Heading.character.rawValue]
        case .characters, .sheets, .backup: []
        }
    }

    private var headings: [String] {
        switch self {
        case .purchases: PurchasesFile.headings
        case .sessions: SessionsFile.headings
        case .characters, .sheets, .backup: []
        }
    }

    func state(of table: CSVTable) -> FileReport.State {
        switch self {
        case .purchases, .sessions: needed.first { !table.has($0) }.map { .lacksColumn($0) } ?? .read(self)
        case .characters, .sheets, .backup: .notImported(self)
        }
    }

    func unknownHeadings(in table: CSVTable) -> [String] {
        headings.isEmpty ? [] : table.headings(besides: headings)
    }
}

/// A file with its rows, as far as it can be read.
struct ReadFile {
    private(set) var report: FileReport
    private(set) var purchases: [PurchasesFile.Row] = []
    private(set) var sessions: [SessionsFile.Row] = []
    let answers: ImportFileAnswers

    init(_ file: ImportFile, answers: ImportFileAnswers) {
        self.answers = answers
        report = FileReport(id: file.id, name: file.name, state: .empty)
        do {
            read(try CSVTable(data: file.data))
        } catch {
            report.state = Self.state(of: error)
        }
    }

    /// The same bytes as `first`, which is read already.
    init(_ file: ImportFile, sameAs first: String) {
        answers = ImportFileAnswers()
        report = FileReport(id: file.id, name: file.name, state: .sameAs(name: first))
    }

    private mutating func read(_ table: CSVTable) {
        let fits = FileKind.fitting(table)
        guard let kind = fits.count == 1 ? fits.first : answers.kind else {
            report.state = .unclear(fits: fits)
            return
        }
        report.state = kind.state(of: table)
        report.unknownHeadings = kind.unknownHeadings(in: table)
        guard case .read = report.state else { return }
        switch kind {
        case .purchases: purchases = PurchasesFile.rows(in: table, answers: answers.reading)
        case .sessions: sessions = SessionsFile.rows(in: table, answers: answers.reading)
        case .characters, .sheets, .backup: break
        }
        let asked = Set((purchases.flatMap(\.troubles) + sessions.flatMap(\.troubles)).compactMap(\.question))
        report.questions = asked.sorted { $0.rawValue < $1.rawValue }
    }

    private static func state(of failure: CSVTable.Failure) -> FileReport.State {
        switch failure {
        case .headingTwice(let heading): .headingTwice(heading)
        case .unreadable(.notUnicode): .notUnicode
        case .unreadable(.openQuote(let row)): .openQuote(line: row)
        case .unreadable(.empty): .empty
        }
    }
}

import Foundation

/// backup.csv: what the other files of a backup are, so that an older app doesn't misread a newer backup.
public struct BackupFile: Hashable, Sendable {
    public static let name = "backup.csv"
    /// Goes up only when an older version would read a file wrongly. A new column needs none: an older version names
    /// it and leaves it out.
    public static let currentFormat = 1

    public enum Failure: Error, Hashable, Sendable {
        /// Made by a later version, which has to be installed first.
        case newerFormat(Int)
        /// The file doesn't say what format it is.
        case noFormat
    }

    private enum Heading: String, CaseIterable {
        case format = "Format", app = "App", version = "Version", saved = "Saved"
        case characters = "Characters", sessions = "Sessions", purchases = "Purchases", files = "Files"
    }

    /// How many lines and files the backup has, so that one that was cut short is noticed.
    public struct Counts: Hashable, Sendable {
        public let characters: Int
        public let sessions: Int
        public let purchases: Int
        /// The sheets, portraits and other files beside the tables.
        public let files: Int

        public init(characters: Int, sessions: Int, purchases: Int, files: Int) {
            self.characters = characters
            self.sessions = sessions
            self.purchases = purchases
            self.files = files
        }
    }

    public let format: Int
    public let version: String
    /// Nil when the file doesn't say, or says it in a way that can't be read.
    public let saved: Date?
    /// Nil when one of them is missing, so that there is nothing to compare with.
    public let counts: Counts?

    public init(version: String, saved: Date, counts: Counts) {
        format = Self.currentFormat
        self.version = version
        self.saved = saved
        self.counts = counts
    }

    public init(table: CSVTable) throws(Failure) {
        let parser = CellParser(table: table, numbers: [], days: [], answers: FileAnswers())
        guard let line = table.lines.first,
              let format = parser.whole(Heading.format.rawValue, in: line, within: 1...Int.max).value
        else { throw .noFormat }
        guard format <= Self.currentFormat else { throw .newerFormat(format) }
        self.format = format
        version = parser.text(Heading.version.rawValue, in: line).value ?? ""
        saved = parser.moment(Heading.saved.rawValue, in: line).value
        let numbers = [Heading.characters, .sessions, .purchases, .files].compactMap {
            parser.whole($0.rawValue, in: line, within: 0...Int.max).value
        }
        counts = numbers.count == 4
            ? Counts(characters: numbers[0], sessions: numbers[1], purchases: numbers[2], files: numbers[3]) : nil
    }

    public var data: Data {
        let numbers = counts.map { [$0.characters, $0.sessions, $0.purchases, $0.files].map(String.init) }
        let about = [String(format), "Chronicle Keeper", version, saved.map(MomentText.text) ?? ""]
        return CSVText.data(of: [Heading.allCases.map(\.rawValue), about + (numbers ?? ["", "", "", ""])])
    }
}

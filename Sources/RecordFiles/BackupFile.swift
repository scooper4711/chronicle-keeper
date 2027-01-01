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
        case format = "Format", app = "App", version = "Version", made = "Made"
    }

    public let format: Int
    public let version: String
    /// Nil when the file doesn't say, or says it in a way that can't be read.
    public let made: Date?

    public init(version: String, made: Date) {
        format = Self.currentFormat
        self.version = version
        self.made = made
    }

    public init(table: CSVTable) throws(Failure) {
        let parser = CellParser(table: table, numbers: [], days: [], answers: FileAnswers())
        guard let line = table.lines.first,
              let format = parser.whole(Heading.format.rawValue, in: line).value, format > 0 else { throw .noFormat }
        guard format <= Self.currentFormat else { throw .newerFormat(format) }
        self.format = format
        version = parser.text(Heading.version.rawValue, in: line).value ?? ""
        made = parser.moment(Heading.made.rawValue, in: line).value
    }

    public var data: Data {
        CSVText.data(of: [
            Heading.allCases.map(\.rawValue),
            [String(format), "Chronicle Keeper", version, made.map(MomentText.text) ?? ""]
        ])
    }
}

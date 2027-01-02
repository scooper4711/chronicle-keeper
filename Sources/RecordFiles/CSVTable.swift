import Foundation

/// A file's rows under their headings. Columns are found by heading, in any order, whatever the case and the spaces.
public struct CSVTable: Sendable {
    public enum Failure: Error, Hashable, Sendable {
        case unreadable(CSVText.Failure)
        /// Two columns have this heading, so which one is meant can't be known.
        case headingTwice(String)
    }

    /// One row below the headings.
    public struct Line: Sendable {
        /// The row's number in the spreadsheet.
        public let number: Int
        fileprivate let cells: [String]
        fileprivate let columns: [String: Int]

        /// The cell without the spaces around it; empty when nothing is in it, nil when the file has no such column.
        public func text(under heading: String) -> String? {
            exactText(under: heading)?.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        /// The cell with its spaces and blank lines, for a text that has to come back as it was.
        public func exactText(under heading: String) -> String? {
            guard let index = columns[CSVTable.plain(heading)] else { return nil }
            return index < cells.count ? cells[index] : ""
        }
    }

    /// The headings as the file writes them.
    public let headings: [String]
    /// The rows that aren't blank.
    public let lines: [Line]
    private let columns: [String: Int]

    public init(data: Data) throws(Failure) {
        let rows: [CSVText.Row]
        do { rows = try CSVText.rows(in: data) } catch { throw .unreadable(error) }
        let filled = rows.filter { !$0.isBlank }
        guard let first = filled.first else { throw .unreadable(.empty) }
        var columns: [String: Int] = [:]
        for (index, heading) in first.cells.enumerated() where !Self.plain(heading).isEmpty {
            guard columns.updateValue(index, forKey: Self.plain(heading)) == nil else { throw .headingTwice(heading) }
        }
        headings = first.cells.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        lines = filled.dropFirst().map { Line(number: $0.number, cells: $0.cells, columns: columns) }
        self.columns = columns
    }

    public func has(_ heading: String) -> Bool { columns[Self.plain(heading)] != nil }

    /// Every line's cell in this column; none when the file has no such column.
    func texts(under heading: String) -> [String] { lines.compactMap { $0.text(under: heading) } }

    /// The headings that none of `known` is, for the preview to name.
    public func headings(besides known: [String]) -> [String] {
        let known = Set(known.map(Self.plain))
        return headings.filter { !known.contains(Self.plain($0)) }
    }

    /// Without spaces and in lower case by Unicode's own rules: by the device's language, a Turkish "I" would
    /// become another letter.
    private static func plain(_ heading: String) -> String {
        String(heading.lowercased().filter { !$0.isWhitespace })
    }
}

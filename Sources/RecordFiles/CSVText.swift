import Foundation

/// Comma-separated text (#310): cells to text and back, as Excel, Numbers and Google Sheets write and read it.
public enum CSVText {
    /// Why a file can't be read as a table at all. One odd line is no such reason.
    public enum Failure: Error, Hashable, Sendable {
        /// The bytes aren't Unicode text: to read them anyway would be to guess at the letters.
        case notUnicode
        /// A quotation mark opens a cell in this row, and none closes it.
        case openQuote(row: Int)
        case empty
    }

    /// One row, with the number a spreadsheet shows beside it. A cell can hold several lines, so this isn't always
    /// the line in the file.
    public struct Row: Hashable, Sendable {
        public let number: Int
        public let cells: [String]

        public init(number: Int, cells: [String]) {
            self.number = number
            self.cells = cells
        }

        public var isBlank: Bool { cells.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }
    }

    /// Excel takes a file for UTF-8 only when it starts with this.
    private static let byteOrderMark = "\u{FEFF}"

    /// Every line ends the way the format's own standard (RFC 4180) and Excel want it. Every cell is guarded here, so
    /// that no column can be forgotten: an ID can come from a stranger's file as well as a name.
    public static func data(of rows: [[String]]) -> Data {
        let lines = rows.map { $0.map { quoted(FormulaGuard.guarded($0)) }.joined(separator: ",") + "\r\n" }
        return Data((byteOrderMark + lines.joined()).utf8)
    }

    public static func rows(in data: Data) throws(Failure) -> [Row] {
        let text = try text(of: data)
        var reader = CellReader(separator: separator(in: text))
        for scalar in text.unicodeScalars { reader.read(scalar) }
        let rows = try reader.finish()
        guard rows.contains(where: { !$0.isBlank }) else { throw .empty }
        return rows
    }

    private static func text(of data: Data) throws(Failure) -> String {
        let isUTF16 = data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])
        guard let text = String(data: data, encoding: isUTF16 ? .utf16 : .utf8) else { throw .notUnicode }
        return text.hasPrefix(byteOrderMark) ? String(text.unicodeScalars.dropFirst()) : text
    }

    /// The separator of the first line that says something: a comma, a semicolon where the comma is the decimal mark,
    /// or a tab.
    private static func separator(in text: String) -> Unicode.Scalar {
        var counts: [Unicode.Scalar: Int] = [",": 0, ";": 0, "\t": 0]
        var isQuoted = false
        var hasText = false
        for scalar in text.unicodeScalars {
            if scalar == "\"" { isQuoted.toggle() }
            if isQuoted { continue }
            if scalar == "\n" || scalar == "\r" {
                if hasText { break }
                counts = counts.mapValues { _ in 0 }
            } else if let count = counts[scalar] {
                counts[scalar] = count + 1
            } else if !scalar.properties.isWhitespace {
                hasText = true
            }
        }
        return [",", ";", "\t"].max { (counts[$0] ?? 0) < (counts[$1] ?? 0) } ?? ","
    }

    private static func quoted(_ cell: String) -> String {
        let needsQuotes = cell.unicodeScalars.contains { [",", ";", "\t", "\"", "\n", "\r"].contains($0) }
            || cell.first?.isWhitespace == true || cell.last?.isWhitespace == true
        return needsQuotes ? "\"" + cell.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : cell
    }
}

/// Reads cells scalar by scalar. Not by `Character`: to Swift, a carriage return and a line feed are one.
private struct CellReader {
    private enum Place {
        case cellStart, plain, quoted, afterQuote
    }

    let separator: Unicode.Scalar
    private var place = Place.cellStart
    private var cell = String.UnicodeScalarView()
    private var cells: [String] = []
    private var rows: [CSVText.Row] = []
    private var endedOnReturn = false

    init(separator: Unicode.Scalar) {
        self.separator = separator
    }

    mutating func read(_ scalar: Unicode.Scalar) {
        let followsReturn = endedOnReturn
        endedOnReturn = false
        if place == .quoted {
            if scalar == "\"" { place = .afterQuote } else { cell.append(scalar) }
        } else if scalar == "\"", place != .plain {
            // Two in a row inside quotes are one that belongs to the cell.
            if place == .afterQuote { cell.append(scalar) }
            place = .quoted
        } else if scalar == separator {
            endCell()
        } else if scalar == "\r" {
            endRow()
            endedOnReturn = true
        } else if scalar == "\n" {
            if !followsReturn { endRow() }
        } else {
            cell.append(scalar)
            place = .plain
        }
    }

    mutating func finish() throws(CSVText.Failure) -> [CSVText.Row] {
        guard place != .quoted else { throw .openQuote(row: rows.count + 1) }
        if place != .cellStart || !cells.isEmpty { endRow() }
        return rows
    }

    private mutating func endCell() {
        cells.append(String(cell))
        cell = String.UnicodeScalarView()
        place = .cellStart
    }

    private mutating func endRow() {
        endCell()
        rows.append(CSVText.Row(number: rows.count + 1, cells: cells))
        cells = []
    }
}

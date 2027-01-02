import ChronicleKeeperKit
import Foundation

/// What one cell of a file says. Nothing is guessed and nothing is dropped quietly: what can't be read keeps its text
/// for the preview.
public enum Cell<Value: Hashable & Sendable>: Hashable, Sendable {
    /// The file has no such column, which never changes anything in the app.
    case missing
    case empty
    case value(Value)
    /// It means two things, and the rest of its column doesn't say which.
    case ambiguous(String)
    case unreadable(String)

    public var value: Value? {
        if case .value(let value) = self { return value }
        return nil
    }

    /// Changes what the app holds to what the file says, for a row whose ID the app knows: an empty cell empties it.
    /// A missing column and a cell that can't be read leave it alone.
    func settle(_ change: (Value?) -> Void) {
        switch self {
        case .empty: change(nil)
        case .value(let value): change(value)
        case .missing, .ambiguous, .unreadable: break
        }
    }

    /// Whether it says something clear, which "nothing" is too.
    var isReadable: Bool {
        switch self {
        case .missing, .empty, .value: true
        case .ambiguous, .unreadable: false
        }
    }

    func map<Other>(_ transform: (Value) -> Other?) -> Cell<Other> {
        switch self {
        case .missing: .missing
        case .empty: .empty
        case .ambiguous(let text): .ambiguous(text)
        case .unreadable(let text): .unreadable(text)
        case .value(let value): transform(value).map { .value($0) } ?? .unreadable("\(value)")
        }
    }
}

/// A cell that can't be taken as it is, and why.
public struct CellTrouble: Hashable, Sendable {
    public let heading: String
    public let text: String
    /// The question about the whole file that would settle it; nil when it can't be read at all.
    public let question: FileAnswers.Question?
}

extension Cell {
    /// Nil when it says something clear. `question` is the one that settles such a cell when it means two things.
    public func trouble(
        under heading: some RawRepresentable<String>, asking question: FileAnswers.Question? = nil
    ) -> CellTrouble? {
        switch self {
        case .missing, .empty, .value: nil
        case .ambiguous(let text): CellTrouble(heading: heading.rawValue, text: text, question: question)
        case .unreadable(let text): CellTrouble(heading: heading.rawValue, text: text, question: nil)
        }
    }
}

/// An amount of money before its character's currency is known.
public struct Amount: Hashable, Sendable, CustomStringConvertible {
    /// In gold pieces or credits.
    public let units: Decimal

    public init(units: Decimal) {
        self.units = units
    }

    public init(copper: Int, in currency: Currency) {
        units = Decimal(copper) / Decimal(Money.copper(perUnitOf: currency))
    }

    public var description: String { "\(units)" }

    /// Nil when it has a fraction of a copper, or is more than the app can hold.
    public func copper(in currency: Currency) -> Int? {
        Int("\(units * Decimal(Money.copper(perUnitOf: currency)))")
    }
}

/// What the player answered where a whole file leaves a question open.
public struct FileAnswers: Hashable, Codable, Sendable {
    public enum Question: String, Hashable, Codable, Sendable {
        case decimalMark, dayOrder
    }

    public var decimalMark: NumberText.DecimalMark?
    public var dayOrder: DayText.Order?

    public init(decimalMark: NumberText.DecimalMark? = nil, dayOrder: DayText.Order? = nil) {
        self.decimalMark = decimalMark
        self.dayOrder = dayOrder
    }
}

/// Reads the cells of a table's lines. A file is written by one program, so the numbers of all its columns settle the
/// decimal mark together, and so do its dates.
struct CellParser {
    private let decimalMark: NumberText.DecimalMark?
    private let dayOrder: DayText.Order?

    init(table: CSVTable, numbers: [String], days: [String], answers: FileAnswers) {
        decimalMark = answers.decimalMark
            ?? NumberText.decimalMark(of: numbers.flatMap(table.texts).map(Self.withoutUnit))
        dayOrder = answers.dayOrder ?? DayText.order(of: days.flatMap(table.texts))
    }

    func text(_ heading: String, in line: CSVTable.Line) -> Cell<String> {
        cell(heading, in: line) { .value(FormulaGuard.unguarded($0)) }
    }

    /// A name or an ID, which is never long.
    func shortText(_ heading: String, in line: CSVTable.Line) -> Cell<String> {
        cell(heading, in: line) { text in
            let plain = FormulaGuard.unguarded(text)
            return plain.utf8.count <= Limits.textBytes ? .value(plain) : .unreadable(text)
        }
    }

    /// A text with the spaces and blank lines around it, as the player left them.
    func exactText(_ heading: String, in line: CSVTable.Line) -> Cell<String> {
        guard let text = line.exactText(under: heading) else { return .missing }
        return text.isEmpty ? .empty : .value(FormulaGuard.unguarded(text))
    }

    /// A file's name below one of the backup's folders, with as many parts as such a name has.
    func fileName(_ heading: String, in line: CSVTable.Line, parts: Int) -> Cell<String> {
        text(heading, in: line).map { DocumentFileName.isPlain($0, parts: parts) ? $0 : nil }
    }

    func number(_ heading: String, in line: CSVTable.Line, within limits: ClosedRange<Decimal>) -> Cell<Decimal> {
        cell(heading, in: line) { number(in: $0, shown: $0, within: limits) }
    }

    func whole(_ heading: String, in line: CSVTable.Line, within limits: ClosedRange<Int>) -> Cell<Int> {
        cell(heading, in: line) { text in
            let limits = Decimal(limits.lowerBound)...Decimal(limits.upperBound)
            let whole = number(in: text, shown: text, within: limits).map { Int("\($0)") }
            // A fraction keeps the text the file has for it too.
            return if case .unreadable = whole { .unreadable(text) } else { whole }
        }
    }

    func amount(_ heading: String, in line: CSVTable.Line) -> Cell<Amount> {
        cell(heading, in: line) { text in
            let units = number(in: Self.withoutUnit(text), shown: text, within: Limits.amount)
            // No currency has anything smaller than a hundredth, a copper piece.
            let isWhole = units.value.map { Int("\($0 * 100)") != nil } ?? true
            return isWhole ? units.map(Amount.init(units:)) : .unreadable(text)
        }
    }

    func day(_ heading: String, in line: CSVTable.Line) -> Cell<CalendarDay> {
        cell(heading, in: line, read: day)
    }

    func moment(_ heading: String, in line: CSVTable.Line) -> Cell<Date> {
        cell(heading, in: line) { text in MomentText.date(of: text).map { .value($0) } ?? .unreadable(text) }
    }

    func yesOrNo(_ heading: String, in line: CSVTable.Line) -> Cell<Bool> {
        cell(heading, in: line) { text in
            switch text.lowercased() {
            case "yes", "y", "true", "x", "1": .value(true)
            case "no", "n", "false", "0": .value(false)
            default: .unreadable(text)
            }
        }
    }

    /// A word of ours, whatever its case.
    func word<Word: CaseIterable & RawRepresentable & Hashable & Sendable>(
        _ heading: String, in line: CSVTable.Line
    ) -> Cell<Word> where Word.RawValue == String {
        cell(heading, in: line) { text in
            Word.allCases.first { $0.rawValue.lowercased() == text.lowercased() }.map { .value($0) }
                ?? .unreadable(text)
        }
    }

    func place(_ heading: String, in line: CSVTable.Line) -> Cell<LedgerPlace> {
        cell(heading, in: line) { text in
            LedgerPlace(text).map { .value($0) } ?? day(in: text).map { .day($0) }
        }
    }

    private func day(in text: String) -> Cell<CalendarDay> {
        switch DayText.meaning(of: text) {
        case .clear(let day): return .value(day)
        case .notADay: return .unreadable(text)
        case .ambiguous:
            guard let dayOrder else { return .ambiguous(text) }
            return DayText.day(in: text, order: dayOrder).map { .value($0) } ?? .unreadable(text)
        }
    }

    /// A number outside the limits is as unreadable as a word, and keeps the text the file has for it.
    private func number(in text: String, shown: String, within limits: ClosedRange<Decimal>) -> Cell<Decimal> {
        let number = number(in: text, shown: shown)
        return number.value.map(limits.contains) ?? true ? number : .unreadable(shown)
    }

    private func number(in text: String, shown: String) -> Cell<Decimal> {
        switch NumberText.meaning(of: text) {
        case .clear(let number): return .value(number)
        case .notANumber: return .unreadable(shown)
        case .ambiguous:
            guard let decimalMark else { return .ambiguous(shown) }
            return NumberText.value(of: text, mark: decimalMark).map { .value($0) } ?? .unreadable(shown)
        }
    }

    private func cell<Value>(
        _ heading: String, in line: CSVTable.Line, read: (String) -> Cell<Value>
    ) -> Cell<Value> {
        guard let text = line.text(under: heading) else { return .missing }
        return text.isEmpty ? .empty : read(text)
    }

    private static func withoutUnit(_ text: String) -> String {
        let lowered = text.lowercased()
        let unit = ["credits", "credit", "cr", "gp"].first { lowered.hasSuffix($0) }
        return String(text.dropLast(unit?.count ?? 0))
    }
}

/// A moment as the files write it: "2026-12-31T18:30:00Z".
enum MomentText {
    static func text(of date: Date) -> String { date.formatted(.iso8601) }
    static func date(of text: String) -> Date? { try? Date(text, strategy: .iso8601) }
}

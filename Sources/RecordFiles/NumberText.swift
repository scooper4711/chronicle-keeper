import Foundation

/// Numbers as people and spreadsheets write them: 13.7, 13,70, 1,234.50 and 1.234,50. What could mean two things is
/// never guessed: "1,234" is settled by the rest of its column or asked about.
public enum NumberText {
    public enum DecimalMark: String, Hashable, Codable, Sendable {
        case point = ".", comma = ","

        fileprivate var character: Character { self == .point ? "." : "," }
        var other: DecimalMark { self == .point ? .comma : .point }
    }

    public enum Meaning: Hashable, Sendable {
        case clear(Decimal)
        /// A mark with three digits behind it: either a decimal mark or one between thousands.
        case ambiguous
        case notANumber
    }

    /// The most digits `Decimal` holds exactly, less some to spare.
    private static let longestNumber = 30

    public static func meaning(of text: String) -> Meaning {
        guard let number = Shape(text) else { return .notANumber }
        switch number.decimalMark {
        case .ambiguous: return .ambiguous
        case .known(let mark): return value(of: text, mark: mark).map(Meaning.clear) ?? .notANumber
        case .none: return value(of: text, mark: .point).map(Meaning.clear) ?? .notANumber
        }
    }

    /// The decimal mark that the clear numbers of a column use; nil when none shows it, or they disagree.
    public static func decimalMark(of column: [String]) -> DecimalMark? {
        let marks = Set(column.compactMap { text -> DecimalMark? in
            guard case .known(let mark) = Shape(text)?.decimalMark else { return nil }
            return mark
        })
        return marks.count == 1 ? marks.first : nil
    }

    /// The number when `mark` is the decimal mark; nil when the text is none then.
    public static func value(of text: String, mark: DecimalMark) -> Decimal? {
        guard let shape = Shape(text) else { return nil }
        let parts = shape.digits.split(separator: mark.character, omittingEmptySubsequences: false)
        guard parts.count <= 2, let whole = parts.first else { return nil }
        let groups = whole.split(separator: mark.other.character, omittingEmptySubsequences: false)
        let isGrouped = groups.count == 1
            || (1...3).contains(groups[0].count) && groups.dropFirst().allSatisfy { $0.count == 3 }
        let fraction = parts.count == 2 ? parts[1] : ""
        guard isGrouped, !fraction.contains(mark.other.character) else { return nil }
        let plain = groups.joined() + "." + fraction
        guard plain.contains(where: \.isNumber), plain.count <= longestNumber,
              let value = Decimal(string: "0" + plain + "0", locale: Locale(identifier: "en_US_POSIX"))
        else { return nil }
        return shape.isNegative ? -value : value
    }

    /// What a number's own marks tell.
    private enum Mark { case known(DecimalMark), ambiguous, none }

    /// The text taken apart: its sign, and its digits with their marks.
    private struct Shape {
        let isNegative: Bool
        let digits: String

        init?(_ text: String) {
            // Spaces between thousands, also the narrow ones that French and Norwegian spreadsheets write.
            var rest = text.filter { !$0.isWhitespace }
            isNegative = rest.hasPrefix("-") || rest.hasPrefix("\u{2212}")
            if isNegative { rest.removeFirst() }
            guard rest.contains(where: { ("0"..."9").contains($0) }),
                  rest.allSatisfy({ ("0"..."9").contains($0) || $0 == "." || $0 == "," }) else { return nil }
            digits = rest
        }

        var decimalMark: Mark {
            let marks = digits.filter { $0 == "." || $0 == "," }
            guard let last = marks.last.flatMap({ DecimalMark(rawValue: String($0)) }) else { return .none }
            if Set(marks).count == 2 { return .known(last) }
            // The same mark twice stands between thousands.
            if marks.count > 1 { return .known(last.other) }
            let sides = digits.split(separator: last.character, omittingEmptySubsequences: false)
            let couldGroup = (1...3).contains(sides[0].count) && !sides[0].hasPrefix("0") && sides[1].count == 3
            return couldGroup ? .ambiguous : .known(last)
        }
    }
}

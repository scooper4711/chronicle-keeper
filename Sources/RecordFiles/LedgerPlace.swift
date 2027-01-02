import PublishedAdventures

/// Where a purchase or a sale belongs in the ledger, as a person writes it: after which adventure.
public enum LedgerPlace: Hashable, Sendable {
    /// Before the first adventure, from the starting gold.
    case start
    /// After the Chronicle with this number: 3 or #003.
    case chronicle(Int)
    /// After the first time the character played this adventure, by its code: "2-13", "Quest 14", "Bounty 10".
    case adventure(String)
    /// After the last adventure up to this day.
    case day(CalendarDay)

    static let startWord = "start"

    /// The session's key that an ID column names; empty for the starting gold.
    public static func key(ofID id: String) -> String { id.lowercased() == startWord ? "" : id }

    /// Nil for a date, which needs the rest of its column, and for anything else.
    init?(_ text: String) {
        if text.lowercased() == Self.startWord {
            self = .start
        } else if let match = text.wholeMatch(of: /#?(\d{1,3})/), let number = Int(match.1), number > 0 {
            self = .chronicle(number)
        } else if let code = ScenarioText.code(in: text) {
            self = .adventure(code)
        } else {
            return nil
        }
    }
}

/// An adventure's number as a file writes it. With the "#": a spreadsheet makes a date of a plain 2-13.
enum ScenarioText {
    static func text(ofCode code: String) -> String { AdventureCode.title(forCode: code) }

    /// The code as `AdventureClassifier` gives it ("2-13", "Quest 14"), also for the short Q14 and B10 that players'
    /// own lists use. A title may follow the number.
    static func code(in text: String) -> String? {
        let words = text.replacing(/^(?i:q)\s*(?=#?\d)/, with: "Quest ")
            .replacing(/^(?i:b)\s*(?=#?\d)/, with: "Bounty ")
        guard let code = AdventureCode.code(typed: words) else { return nil }
        guard let match = code.wholeMatch(of: /(\d+)-(\d+)/) else { return code }
        guard let season = Int(match.1), season < 100 else { return nil }
        return AdventureCode.code(typed: "\(season)-\(match.2)")
    }
}

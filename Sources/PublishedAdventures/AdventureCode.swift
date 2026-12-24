import Foundation

/// The number an adventure goes by, which the Sessions tab, a chronicle sheet, a catalog and the user all write
/// differently.
public enum AdventureCode {
    /// The code in any text that names an adventure, such as the title line of its chronicle sheet: "Pathfinder
    /// Society Scenario #1–00:", "Scenario # 2-13", "Quest #22", "Bounty #19:" or "Pathfinder Society 8-01: Intro
    /// to the Year…", which has no "#". The same adventure gets the same code from its session and from its sheet.
    public static func code(inText text: String) -> String? {
        let plain = text.replacing(/[–—]/, with: "-").replacing(/#\s+/, with: "#")
        if let match = plain.firstMatch(of: seasonPattern) { return "\(match.1)-\(match.2)" }
        if let match = plain.firstMatch(of: questPattern) { return "Quest \(match.1)" }
        if let match = plain.firstMatch(of: bountyPattern) { return "Bounty \(match.1)" }
        if let match = plain.firstMatch(of: unmarkedSeasonPattern) { return "\(match.1)-\(match.2)" }
        return nil
    }

    /// The code in what the user typed as a scenario number: "6-04", "#6-4", "quest 14" or "Bounty #19", and
    /// anything `code(inText:)` reads. A scenario's number gets its two digits, as paizo.com writes it.
    public static func code(typed text: String) -> String? {
        let plain = text.trimmingCharacters(in: .whitespaces).replacing(/[–—]/, with: "-")
        if let match = plain.wholeMatch(of: typedSeasonPattern), let number = Int(match.2) {
            return "\(match.1)-" + (number < 10 ? "0\(number)" : "\(number)")
        }
        if let match = plain.wholeMatch(of: typedSeriesPattern) {
            return "\(match.1.capitalized) \(match.2)"
        }
        return code(inText: plain)
    }

    /// A title that carries a code and nothing else, for an adventure known only by its number: "#6-04",
    /// "Quest #14", "Bounty #19". `code(of:)` and `kind(of:)` read it like paizo.com's own titles.
    public static func title(forCode code: String) -> String {
        if code.wholeMatch(of: typedSeasonPattern) != nil { return "#\(code)" }
        guard let match = code.wholeMatch(of: typedSeriesPattern) else { return code }
        return "\(match.1.capitalized) #\(match.2)"
    }

    // Regex is not Sendable, but these literals are never mutated, so sharing them is safe.

    nonisolated(unsafe) public static let seasonPattern = /#(\d+)-(\d+)/
    /// A season and number with no "#", as season 8's sheets print it: "Pathfinder Society 8-01:".
    nonisolated(unsafe) private static let unmarkedSeasonPattern = /Society (\d+)-(\d+):/
    /// "Quest #3" or "Quest (Series 2) #14", and not a scenario with "Quest" in its name, such as "#3-09: The Quest
    /// for Perfection—Part I - [Some Con] PFS #3-09: …", whose later "#3" would otherwise read as the quest's number.
    nonisolated(unsafe) public static let questPattern = /Quest(?: \(Series \d+\))? #(\d+)/
    nonisolated(unsafe) public static let bountyPattern = /Bounty #(\d+)/
    /// "6-04" or "#6-4", alone.
    nonisolated(unsafe) private static let typedSeasonPattern = /#?\s*(\d+)\s*-\s*(\d+)/
    /// "Quest 14" or "bounty #19", alone.
    nonisolated(unsafe) private static let typedSeriesPattern = /(?i)(quest|bounty)\s*#?\s*(\d+)/
}

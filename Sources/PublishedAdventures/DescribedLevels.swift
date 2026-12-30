import Foundation

/// The levels paizo.com gives in an adventure's description, which it words in many ways.
public enum DescribedLevels {
    /// The level range from a description such as "designed for 1st- through 4th-level characters", "designed for
    /// levels 1–4 (subtiers 1–2 and 3–4)", "for 5th-6th level characters" or "designed for 5th to 9th level
    /// characters (Tiers: 5–6 and 8–9)": Paizo has worded it many ways over the years.
    public static func levels(in description: String) -> ClosedRange<Int>? {
        let text = description.replacingOccurrences(of: "–", with: "-")
        for pattern in [ordinalRangePattern, levelsPattern] {
            if let match = text.firstMatch(of: pattern) {
                let (lowest, highest) = (Int(match.1) ?? 1, Int(match.2) ?? 1)
                return min(lowest, highest)...max(lowest, highest)
            }
        }
        for pattern in [ordinalLevelPattern, singleLevelPattern] {
            if let match = text.firstMatch(of: pattern) {
                let level = Int(match.1) ?? 1
                return level...level
            }
        }
        return nil
    }

    // Regex is not Sendable, but these literals are never mutated, so sharing them is safe.

    /// "1st- through 4th-level", "5th to 9th level", "5th-6th level".
    nonisolated(unsafe) private static let ordinalRangePattern =
        /(\d+)(?:st|nd|rd|th)-?(?: through | to )?(\d+)(?:st|nd|rd|th)[- ]level/
    /// "levels 1-4", "Levels 7-11", "level 1-2".
    nonisolated(unsafe) private static let levelsPattern = /[Ll]evels? (\d+)\s*-\s*(\d+)/
    /// "for 3rd-level characters", "for 12th level characters".
    nonisolated(unsafe) private static let ordinalLevelPattern = /for (\d+)(?:st|nd|rd|th)[- ]level/
    /// "designed for level 1".
    nonisolated(unsafe) private static let singleLevelPattern = /for level (\d+)/
}

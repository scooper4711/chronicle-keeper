import Foundation
import PublishedAdventures

/// The one place that says which levels an adventure is for (#202). Ask a session (`PlayedSession.levelRange`) or an
/// `AdventureEntry` where there is one.
enum AdventureLevels {
    /// paizo.com's description where it gives the levels, else the table the app ships with; nil when neither does.
    static func range(of adventure: AdventureReference, in campaign: Campaign) -> LevelRange? {
        described(in: adventure.summary) ?? shipped(for: adventure.title, in: campaign)
    }

    private static func shipped(for title: String, in campaign: Campaign) -> LevelRange? {
        guard let campaign = campaign.published else { return nil }
        return LevelTable.bundled.levels(of: title, in: campaign)
            .map { LevelRange(lowest: $0.lowerBound, highest: $0.upperBound) }
    }

    /// The level range from a description such as "designed for 1st- through 4th-level characters", "designed for
    /// levels 1–4 (subtiers 1–2 and 3–4)", "for 5th-6th level characters" or "designed for 5th to 9th level
    /// characters (Tiers: 5–6 and 8–9)": Paizo has worded it many ways over the years.
    static func described(in summary: String) -> LevelRange? {
        let text = summary.replacingOccurrences(of: "–", with: "-")
        for pattern in [ordinalRangePattern, levelsPattern] {
            if let match = text.firstMatch(of: pattern) {
                return LevelRange(lowest: Int(match.1) ?? 1, highest: Int(match.2) ?? 1)
            }
        }
        for pattern in [ordinalLevelPattern, singleLevelPattern] {
            if let match = text.firstMatch(of: pattern) {
                let level = Int(match.1) ?? 1
                return LevelRange(lowest: level, highest: level)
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

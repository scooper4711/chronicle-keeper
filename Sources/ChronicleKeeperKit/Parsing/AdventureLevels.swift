import Foundation
import PublishedAdventures

/// The one place that says which levels an adventure is for (#202). Ask a session's `SessionProgress`, which
/// has the levels it was reckoned with.
enum AdventureLevels {
    /// paizo.com's description where it gives the levels, else the table: what the app ships with, then what Warhorn
    /// said of a newer adventure. Nil when none does.
    static func range(
        of adventure: AdventureReference, in campaign: Campaign, table: LevelTable
    ) -> LevelRange? {
        (DescribedLevels.levels(in: adventure.summary)
            ?? campaign.published.flatMap { table.levels(of: adventure.title, in: $0) })
            .map { LevelRange(lowest: $0.lowerBound, highest: $0.upperBound) }
    }

    /// Whether those levels are only Warhorn's word, which the app says wherever they hold a Chronicle.
    static func areLearned(of adventure: AdventureReference, in campaign: Campaign, table: LevelTable) -> Bool {
        DescribedLevels.levels(in: adventure.summary) == nil
            && campaign.published.map { table.hasLearned(adventure.title, in: $0) } == true
    }
}

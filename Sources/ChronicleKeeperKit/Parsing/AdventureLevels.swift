import Foundation
import PublishedAdventures

/// The one place that says which levels an adventure is for (#202). Ask a session (`PlayedSession.levelRange`) or an
/// `AdventureEntry` where there is one.
enum AdventureLevels {
    /// paizo.com's description where it gives the levels, else the table the app ships with; nil when neither does.
    static func range(
        of adventure: AdventureReference, in campaign: Campaign, table: LevelTable = .bundled
    ) -> LevelRange? {
        (DescribedLevels.levels(in: adventure.summary)
            ?? campaign.published.flatMap { table.levels(of: adventure.title, in: $0) })
            .map { LevelRange(lowest: $0.lowerBound, highest: $0.upperBound) }
    }
}

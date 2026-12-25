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
            .map(LevelRange.init)
    }

    /// Whether the session's levels are only Warhorn's word, neither paizo.com's nor the shipped table's. The app says
    /// so where it shows them. A sheet added ahead of its report has Warhorn's in place of a description (R1.14).
    static func areWarhorns(for session: PlayedSession, table: LevelTable) -> Bool {
        let adventure = session.adventure
        guard let campaign = session.campaign.published else { return false }
        let isDescribed = DescribedLevels.levels(in: adventure.summary) != nil
        if table.hasLearned(adventure.title, in: campaign) { return !isDescribed }
        return isDescribed && !session.isReported && adventure.productID.isEmpty
            && table.levels(of: adventure.title, in: campaign) == nil
    }
}

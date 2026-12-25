import Foundation
import PublishedAdventures

/// A published adventure as a catalog names it, before the app works out its code and kind.
public struct PublishedAdventure: Hashable, Sendable {
    public let campaign: Campaign
    public let title: String
    public var levelRange: LevelRange?
    public var isRepeatable = false
    public var coverArt: URL?

    public init(campaign: Campaign, title: String) {
        self.campaign = campaign
        self.title = title
    }
}

/// An adventure a character might play.
public struct AdventureEntry: Hashable, Sendable, Identifiable {
    public let campaign: Campaign
    /// Paizo's product ID as a session links to it, or empty for an adventure known only from a catalog.
    public let productID: String
    /// "6-04", "Quest 15", "Bounty 19", or empty when the title has no number.
    public let code: String
    public let title: String
    public let kind: AdventureKind
    /// For a session's adventure, what its description or the shipped table says; `AdventureCatalog` gives it the
    /// levels its session was reckoned with.
    public internal(set) var levelRange: LevelRange?
    public var isRepeatable: Bool
    /// Where the cover is, for an adventure a catalog knows or whose cover was looked up.
    public var coverArt: URL?
    /// The title's `AdventureTitle.nameKey`, worked out once: comparing entries is most of what a search does.
    let nameKey: String

    /// The adventure's campaign with its code, or with its name when it has none.
    public var id: String { "\(campaign.shortName)|\(code.isEmpty ? nameKey : code)" }

    public init(reference: AdventureReference, campaign: Campaign) {
        self.campaign = campaign
        productID = reference.productID
        code = AdventureClassifier.code(of: reference) ?? ""
        title = reference.title
        nameKey = AdventureTitle.nameKey(reference.title)
        kind = AdventureClassifier.kind(of: reference)
        levelRange = AdventureLevels.range(of: reference, in: campaign, table: .bundled)
        isRepeatable = kind.isRepeatable
        coverArt = nil
    }

    public init(published adventure: PublishedAdventure) {
        let reference = AdventureReference(productID: "", title: adventure.title, summary: "")
        campaign = adventure.campaign
        productID = ""
        code = AdventureClassifier.code(of: reference) ?? ""
        title = adventure.title
        nameKey = AdventureTitle.nameKey(adventure.title)
        kind = AdventureClassifier.kind(ofPublished: adventure.title)
        levelRange = adventure.levelRange
        isRepeatable = adventure.isRepeatable || kind.isRepeatable
        coverArt = adventure.coverArt
    }

    /// Whether both have the same number in the same campaign, which levels need: a name can be alike by chance.
    func hasSameNumber(as other: AdventureEntry) -> Bool {
        campaign == other.campaign && !code.isEmpty && code == other.code
    }

    /// Whether a session was this adventure.
    public func matches(_ session: PlayedSession) -> Bool {
        isSameAdventure(as: session.adventureEntry)
    }

    /// The same code in the same campaign, or the same name when either has no code: a catalog numbers some
    /// adventures that the Sessions tab only names, such as "Intro: Year of Boundless Wonder". A product alone doesn't
    /// decide, as one can hold several adventures, each with its Chronicle: the Beginner Box's Upper and Lower Dungeon.
    public func isSameAdventure(as other: AdventureEntry) -> Bool {
        guard campaign == other.campaign else { return false }
        if !code.isEmpty, !other.code.isEmpty { return code == other.code }
        return AdventureTitle.isSameKey(nameKey, other.nameKey)
    }
}

/// The adventures the player's sessions name, to which a search adds the published ones.
public struct AdventureCatalog: Sendable {
    public let entries: [AdventureEntry]

    /// `covers` are the ones saved with the account, by entry ID.
    public init(sessions: [PlayedSession], covers: [String: URL] = [:]) {
        let played = sessions.map { session in
            var entry = session.adventureEntry
            entry.coverArt = covers[entry.id]
            return entry
        }
        entries = Self.merged(published: [], own: played)
    }

    public init(roster: CharacterRoster, covers: [String: URL] = [:]) {
        let played = roster.characters.flatMap(\.sessions).map { progress in
            var entry = progress.session.adventureEntry
            entry.levelRange = progress.levels
            entry.coverArt = covers[entry.id]
            return entry
        }
        entries = Self.merged(published: [], own: played)
    }

    /// Entries whose title or code contains the text, in the given campaign or all of them.
    public func search(_ text: String, campaign: Campaign? = nil) -> [AdventureEntry] {
        let needle = text.trimmingCharacters(in: .whitespaces)
        return entries.filter { entry in
            (campaign == nil || entry.campaign == campaign)
                && (needle.isEmpty || entry.title.localizedCaseInsensitiveContains(needle)
                    || entry.code.localizedCaseInsensitiveContains(needle))
        }
    }

    /// One entry per adventure, in the list's order. A published adventure stands for the sessions that played it,
    /// as its title is spelled the same for everyone.
    public static func merged(published: [AdventureEntry], own: [AdventureEntry]) -> [AdventureEntry] {
        var kept: [AdventureEntry] = []
        for entry in published + own where !kept.contains(where: entry.isSameAdventure) {
            kept.append(entry)
        }
        return kept.sorted(by: isBefore)
    }

    /// By campaign, in the sidebar's order, then by title, numbers in order ("#6-04" before "#6-10").
    private static func isBefore(_ first: AdventureEntry, _ second: AdventureEntry) -> Bool {
        if first.campaign.sortOrder != second.campaign.sortOrder {
            return first.campaign.sortOrder < second.campaign.sortOrder
        }
        return first.title.localizedStandardCompare(second.title) == .orderedAscending
    }
}

extension PlayedSession {
    /// The adventure the session played, as "Who can play…?" lists it.
    public var adventureEntry: AdventureEntry { AdventureEntry(reference: adventure, campaign: campaign) }
}

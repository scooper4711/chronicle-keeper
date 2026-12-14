import Foundation

/// Everything the app reads from My Organized Play in one refresh.
public struct AccountSnapshot: Codable, Sendable {
    public let characters: [CharacterSummary]
    public let sessions: [PlayedSession]
    public let boons: [Boon]
    public let fetchedAt: Date
    /// The Summary tab's button for the player's ID card; nil in a snapshot saved before the app read it.
    public var card: OrganizedPlayCardLink?
    /// Where each adventure's cover is, by `AdventureEntry.id`. Not from paizo.com: `CoverFinder` looks them up
    /// once the account is read, and a refresh carries them over.
    public var covers: [String: URL] = [:]

    public init(characters: [CharacterSummary], sessions: [PlayedSession], boons: [Boon] = [], fetchedAt: Date) {
        self.characters = characters
        self.sessions = sessions
        self.boons = boons
        self.fetchedAt = fetchedAt
    }

    private enum CodingKeys: String, CodingKey { case characters, sessions, boons, fetchedAt, card, covers }

    /// Reads a snapshot saved before the app read boons or looked up covers as having none.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            characters: try values.decode([CharacterSummary].self, forKey: .characters),
            sessions: try values.decode([PlayedSession].self, forKey: .sessions),
            boons: try values.decodeIfPresent([Boon].self, forKey: .boons) ?? [],
            fetchedAt: try values.decode(Date.self, forKey: .fetchedAt))
        card = try values.decodeIfPresent(OrganizedPlayCardLink.self, forKey: .card)
        covers = try values.decodeIfPresent([String: URL].self, forKey: .covers) ?? [:]
    }
}

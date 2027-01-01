import ChronicleKeeperKit
import Foundation
import PublishedAdventures

/// What was found about adventures: their covers by `AdventureEntry.id`, and the levels the app didn't know.
public struct AdventureFacts: Sendable {
    public var covers: [String: URL] = [:]
    public var levels: [AdventureRow] = []
}

/// Finds the cover of an adventure a session played, and its levels where the app doesn't know them: in the table the
/// app ships with for an adventure that has no number, and in the catalog "Who can play…?" searches for one that has.
public struct CoverFinder: Sendable {
    private let search: any AdventureSearching
    private let table: CoverTable

    public init(search: any AdventureSearching, table: CoverTable = .bundled) {
        self.search = search
        self.table = table
    }

    /// What the table or the catalog has of the adventure. Only a numbered adventure is asked for, by its number.
    public func facts(of adventure: AdventureEntry) async throws -> AdventureFacts {
        var facts = AdventureFacts()
        let number = Self.searchText(for: adventure)
        guard !number.isEmpty else {
            facts.covers[adventure.id] = adventure.campaign.published
                .flatMap { table.cover(of: adventure.title, in: $0) }
            return facts
        }
        let found = try await search.adventures(matching: number, in: [adventure.campaign]).adventures
        facts.covers[adventure.id] = found.first(where: adventure.isSameAdventure)?.coverArt
        if adventure.levelRange == nil {
            facts.levels = found.filter(adventure.hasSameNumber).compactMap(\.row)
        }
        return facts
    }

    /// Whether the catalog may know levels the app doesn't: only for an adventure with a number.
    static func asksForLevels(of adventure: AdventureEntry) -> Bool {
        adventure.levelRange == nil && !searchText(for: adventure).isEmpty
    }

    /// The published adventure with this number, as the catalog names it, with its levels and cover; nothing when
    /// the catalog doesn't list it. For a chronicle sheet whose session paizo.com doesn't list yet (R1.14).
    public func adventure(code: String, in campaign: Campaign) async throws -> AdventureEntry? {
        let title = AdventureCode.title(forCode: code)
        let wanted = AdventureEntry(
            reference: AdventureReference(productID: "", title: title, summary: ""), campaign: campaign)
        let number = Self.searchText(for: wanted)
        guard !number.isEmpty else { return nil }
        return try await search.adventures(matching: number, in: [campaign]).adventures
            .first(where: wanted.isSameAdventure)
    }

    /// What there is of these adventures, looked up one after another until the task is canceled or the catalog can't
    /// be reached. Nothing is asked for twice: what isn't found waits for another time, and nobody is told.
    public func facts(of adventures: [AdventureEntry]) async -> AdventureFacts {
        var all = AdventureFacts()
        for adventure in adventures where !Task.isCancelled {
            guard let found = try? await facts(of: adventure) else { break }
            all.covers.merge(found.covers) { _, new in new }
            all.levels += found.levels
        }
        return all
    }

    /// The number that finds the adventure in the catalog ("6-04", "Bounty 14", "Quest (Series 2) #14"), or
    /// nothing for an adventure without one. The event a session was played at is no part of it.
    static func searchText(for adventure: AdventureEntry) -> String {
        if adventure.code.firstMatch(of: seasonCodePattern) != nil || adventure.code.hasPrefix("Bounty") {
            return adventure.code
        }
        let quest = AdventureTitle.withoutEvent(adventure.title).firstMatch(of: AdventureCode.questPattern)
        return quest.map { String($0.0) } ?? ""
    }

    // Regex is not Sendable, but this literal is never mutated, so sharing it is safe.

    nonisolated(unsafe) private static let seasonCodePattern = /^\d+-\d+$/
}

extension AdventureEntry {
    /// The adventure as the account keeps its levels; nil when the catalog gives none.
    fileprivate var row: AdventureRow? {
        guard let campaign = campaign.published, let levelRange else { return nil }
        return AdventureRow(
            campaign: campaign.shortName, name: title, levels: levelRange.lowest...levelRange.highest)
    }
}

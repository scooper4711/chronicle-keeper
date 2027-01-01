import ChronicleKeeperKit
import Foundation
// Only these: the kit has an HTTPClient of its own, with the name of ours.
import struct OrganizedPlay.CatalogError
import struct OrganizedPlay.WarhornCatalog

/// Where "Who can play…?" looks up the adventures Paizo has published.
public protocol AdventureSearching: Sendable {
    /// The published adventures of these campaigns whose code or title contains the text.
    func adventures(matching text: String, in campaigns: [Campaign]) async throws -> AdventureSearchResults
}

public struct AdventureSearchResults: Hashable, Sendable {
    public var adventures: [AdventureEntry]
    /// False when the catalog had more matches than the search read.
    public var isComplete: Bool

    public static let none = AdventureSearchResults(adventures: [], isComplete: true)

    public init(adventures: [AdventureEntry], isComplete: Bool) {
        self.adventures = adventures
        self.isComplete = isComplete
    }
}

/// Searches Warhorn's catalog of scenarios (warhorn.net) with the kit's `WarhornCatalog`, for the app's own campaigns
/// and entries. Only the text being searched for is sent.
public struct WarhornSearch: AdventureSearching {
    private let catalog: WarhornCatalog

    public init(http: any HTTPClient) {
        catalog = WarhornCatalog(http: CatalogConnection(http: http))
    }

    public func adventures(matching text: String, in campaigns: [Campaign]) async throws -> AdventureSearchResults {
        let found = try await catalog.adventures(matching: text, in: campaigns.compactMap(\.published))
        let entries = found.adventures.map(AdventureEntry.init(published:))
        // Warhorn can list one number under two titles, which the kit keeps apart.
        let adventures = AdventureCatalog.merged(published: entries, own: []).map { adventure in
            var adventure = adventure
            // Which of two titles is right nobody knows, and wrong levels would change a character.
            if entries.filter(adventure.hasSameNumber).contains(where: { $0.levelRange != adventure.levelRange }) {
                adventure.levelRange = nil
            }
            return adventure
        }
        return AdventureSearchResults(adventures: adventures, isComplete: found.isComplete)
    }
}

/// What to tell the player when the published adventures can't be searched. Their own adventures still are.
public enum AdventureSearchFailure {
    public static func text(for error: Error) -> String {
        if let urlError = error as? URLError, offlineCodes.contains(urlError.code) {
            return "You are not connected to the internet, so only your own adventures are listed."
        }
        let detail = (error as? CatalogError)?.reason ?? error.localizedDescription
        return "The published adventures couldn't be searched (\(detail)), so only your own are listed."
    }

    private static let offlineCodes: Set<URLError.Code> = [
        .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff
    ]
}

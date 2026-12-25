import Foundation

/// One published adventure as the app's file lists it, under the name and campaign code Warhorn gives it.
/// `scripts/update-adventures.sh` writes the file from Warhorn's catalog. The saved account has rows too, for the
/// adventures newer than that file (`LevelTable.learning`).
public struct AdventureRow: Codable, Hashable, Sendable {
    public let campaign: String
    public let name: String
    /// The levels it is for; Warhorn gives a few adventures none.
    public let lowest: Int?
    public let highest: Int?
    /// Its cover, for an adventure a session names without a number.
    public let cover: URL?

    public init(campaign: String, name: String, levels: ClosedRange<Int>? = nil, cover: URL? = nil) {
        self.campaign = campaign
        self.name = name
        lowest = levels?.lowerBound
        highest = levels?.upperBound
        self.cover = cover
    }

    /// The rows the app ships with.
    public static let bundled = readBundled()

    private static func readBundled() -> [AdventureRow] {
        guard let url = Bundle.module.url(forResource: "adventures", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let rows = try? JSONDecoder().decode([AdventureRow].self, from: data)
        else { return [] }
        return rows
    }
}

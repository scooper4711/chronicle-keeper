import Foundation
import OrganizedPlay

/// The levels of every published adventure, for the sessions paizo.com gives none for (#202). Wrong levels would
/// change a character's level, so an adventure this can't tell for certain has none here.
public struct LevelTable: Sendable {
    private struct Key: Hashable {
        let campaign: SocietyCampaign
        /// The adventure's number ("1-15", "Quest 14"), or its name's key.
        let name: String
    }

    /// The table the app ships with.
    public static let bundled = LevelTable(rows: AdventureRow.bundled)

    /// A table that knows nothing, for what paizo.com's descriptions say alone.
    public static let empty = LevelTable(rows: [])

    private let byCode: [Key: ClosedRange<Int>]
    private let byName: [Key: ClosedRange<Int>]
    /// The levels Warhorn gave for adventures the shipped rows don't know, by number alone.
    private var learned: [Key: ClosedRange<Int>] = [:]

    public init(rows: [AdventureRow]) {
        let adventures = rows.compactMap(Adventure.init(row:))
        byCode = Self.unambiguous(adventures) { AdventureCode.code(inText: $0) }
        byName = Self.unambiguous(adventures) { AdventureTitle.nameKey($0) }
    }

    /// By number within the campaign, as "1-15" is an adventure in three of them; without a number, by the whole name.
    public func levels(of title: String, in campaign: SocietyCampaign) -> ClosedRange<Int>? {
        if let code = AdventureCode.code(inText: title) {
            let key = Key(campaign: campaign, name: code)
            return byCode[key] ?? learned[key]
        }
        return byName[Key(campaign: campaign, name: AdventureTitle.nameKey(title))]
    }

    /// This table with rows Warhorn gave since the app shipped. They count only for a numbered adventure that this
    /// table has no levels for: a name that is only alike must never change a character.
    public func learning(_ rows: [AdventureRow]) -> LevelTable {
        var table = self
        for adventure in rows.compactMap(Adventure.init(row:)) {
            guard let code = AdventureCode.code(inText: adventure.title) else { continue }
            table.learned[Key(campaign: adventure.campaign, name: code)] = adventure.levels
        }
        return table
    }

    /// Whether the levels this gives for the adventure are ones it learned, and not the shipped ones.
    public func hasLearned(_ title: String, in campaign: SocietyCampaign) -> Bool {
        guard let code = AdventureCode.code(inText: title) else { return false }
        let key = Key(campaign: campaign, name: code)
        return byCode[key] == nil && learned[key] != nil
    }

    /// The levels by what `name` makes of each title, without a name that two adventures of different levels share.
    private static func unambiguous(
        _ adventures: [Adventure], by name: (String) -> String?
    ) -> [Key: ClosedRange<Int>] {
        var levels: [Key: Set<ClosedRange<Int>>] = [:]
        for adventure in adventures {
            guard let name = name(adventure.title), !name.isEmpty else { continue }
            levels[Key(campaign: adventure.campaign, name: name), default: []].insert(adventure.levels)
        }
        return levels.compactMapValues { $0.count == 1 ? $0.first : nil }
    }
}

/// A row with levels a character can have, with its title spelled as paizo.com does.
private struct Adventure {
    let campaign: SocietyCampaign
    let title: String
    let levels: ClosedRange<Int>

    init?(row: AdventureRow) {
        guard let campaign = SocietyCampaign(code: row.campaign), let levels = row.levels else { return nil }
        self.campaign = campaign
        title = WarhornName.paizoTitle(of: row.name)
        self.levels = levels
    }
}

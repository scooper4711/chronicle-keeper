import Foundation

/// How the characters of each game are ordered in the sidebar (R3.10).
public enum CharacterSort: String, CaseIterable, Sendable, Identifiable {
    /// paizo.com's order: by character number.
    case number
    case name
    /// Highest level first.
    case level
    /// The most recent session first; a character who never played comes last.
    case lastPlayed

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .number: "Character Number"
        case .name: "Name"
        case .level: "Level"
        case .lastPlayed: "Last Played"
        }
    }
}

/// Which characters the sidebar shows (R3.10): those whose name or number holds the search text, in the games not
/// hidden, at a level in the range.
public struct CharacterFilter: Hashable, Sendable {
    public var searchText = ""
    /// The games turned off, by `Campaign.shortName`.
    public var hiddenGames: Set<String> = []
    /// Nil shows every level.
    public var levels: LevelRange?

    public init(searchText: String = "", hiddenGames: Set<String> = [], levels: LevelRange? = nil) {
        self.searchText = searchText
        self.hiddenGames = hiddenGames
        self.levels = levels
    }

    /// True when a game is hidden or the levels are limited: what the filter menu's icon shows. The search shows in
    /// its own field.
    public var isNarrowing: Bool { !hiddenGames.isEmpty || levels != nil }

    public func shows(_ campaign: Campaign) -> Bool {
        !hiddenGames.contains(campaign.shortName)
    }

    public func shows(_ record: CharacterRecord) -> Bool {
        shows(record.campaign) && (levels?.contains(record.level.level) ?? true) && matchesSearch(record)
    }

    private func matchesSearch(_ record: CharacterRecord) -> Bool {
        let text = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty || record.name.localizedStandardContains(text) || record.id.contains(text)
    }
}

/// The two ends of the level filter as the menu sets them (R3.10): 0 is an open end ("Any"). Choosing an end past
/// the other pulls the other along, so the end just chosen shows what was chosen.
public struct LevelEnds: Hashable, Sendable {
    public static let levels = 1...20
    public private(set) var lowest: Int
    public private(set) var highest: Int

    public init(lowest: Int = 0, highest: Int = 0) {
        (self.lowest, self.highest) = (lowest, highest)
    }

    /// Nil when both ends are open; an open end is level 1 or 20.
    public var range: LevelRange? {
        guard lowest > 0 || highest > 0 else { return nil }
        return LevelRange(lowest: lowest > 0 ? lowest : Self.levels.lowerBound,
                          highest: highest > 0 ? highest : Self.levels.upperBound)
    }

    public mutating func setLowest(_ level: Int) {
        lowest = level
        if level > 0 && highest > 0 && highest < level { highest = level }
    }

    public mutating func setHighest(_ level: Int) {
        highest = level
        if level > 0 && lowest > level { lowest = level }
    }
}

/// One game's characters in the sidebar.
public struct CharacterSection: Hashable, Sendable, Identifiable {
    public let campaign: Campaign
    public let characters: [CharacterRecord]

    public var id: Campaign { campaign }
}

extension CharacterRoster {
    /// The games' sections in sidebar order, each sorted and filtered; a game left without characters has none.
    public func sections(sortedBy sort: CharacterSort, filter: CharacterFilter) -> [CharacterSection] {
        campaigns.compactMap { campaign in
            let shown = characters(in: campaign).filter(filter.shows).sorted(by: sort.isBefore)
            return shown.isEmpty ? nil : CharacterSection(campaign: campaign, characters: shown)
        }
    }
}

extension CharacterSort {
    /// Ties go by character number, so the order never depends on how paizo.com listed them.
    func isBefore(_ first: CharacterRecord, _ second: CharacterRecord) -> Bool {
        switch self {
        case .number:
            return Self.byNumber(first, second)
        case .name:
            let order = first.name.localizedStandardCompare(second.name)
            return order == .orderedSame ? Self.byNumber(first, second) : order == .orderedAscending
        case .level:
            let (one, two) = (first.level.level, second.level.level)
            return one == two ? Self.byNumber(first, second) : one > two
        case .lastPlayed:
            let (one, two) = (first.lastPlayed ?? .distantPast, second.lastPlayed ?? .distantPast)
            return one == two ? Self.byNumber(first, second) : one > two
        }
    }

    /// "123456-2010" after "123456-2009", as numbers.
    private static func byNumber(_ first: CharacterRecord, _ second: CharacterRecord) -> Bool {
        first.id.localizedStandardCompare(second.id) == .orderedAscending
    }
}

extension CharacterRecord {
    /// The day of the character's most recent session, or nil when no session has a day.
    public var lastPlayed: Date? {
        sessions.compactMap(\.date.day).max()
    }
}

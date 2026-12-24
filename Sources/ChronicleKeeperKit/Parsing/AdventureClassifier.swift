import Foundation
import PublishedAdventures

/// Works out what kind of adventure a session was, from its title and the product description the session links to.
/// Its levels are `AdventureLevels`' to say.
public enum AdventureClassifier {
    /// A title that numbers a quest outranks the description, which calls some quests scenarios.
    public static func kind(of adventure: AdventureReference) -> AdventureKind {
        if adventure.title.firstMatch(of: AdventureCode.questPattern) != nil { return questKind(adventure.title) }
        return kindFromSummary(adventure) ?? kindFromTitle(adventure.title)
    }

    /// The kind of an adventure a catalog names, which has no description to go by: its number says what it is.
    /// Only a numbered quest counts as one, so that "The Ranger's Request" and "Quest for the Frozen Flame" don't.
    public static func kind(ofPublished title: String) -> AdventureKind {
        if title.firstMatch(of: AdventureCode.questPattern) != nil { return questKind(title) }
        if title.firstMatch(of: AdventureCode.bountyPattern) != nil { return .bounty }
        if title.firstMatch(of: AdventureCode.seasonPattern) != nil || title.hasPrefix("Intro") { return .scenario }
        return title.firstMatch(of: longAdventurePattern) == nil ? .other : .adventure
    }

    /// A short code that identifies an adventure across title spellings: "6-04", "Quest 14", "Bounty 19".
    public static func code(of adventure: AdventureReference) -> String? {
        AdventureCode.code(inText: adventure.title)
    }

    // MARK: - Kind

    private static func kindFromSummary(_ adventure: AdventureReference) -> AdventureKind? {
        guard let match = adventure.summary.firstMatch(of: summaryKindPattern) else { return nil }
        switch match.1.lowercased() {
        case "scenario", "special": return .scenario
        case "quest": return questKind(adventure.title)
        case "bounty": return .bounty
        default: return .adventure
        }
    }

    private static func kindFromTitle(_ title: String) -> AdventureKind {
        let lowered = title.lowercased()
        if lowered.contains("bounty") { return .bounty }
        if lowered.contains("quest") { return questKind(title) }
        if title.firstMatch(of: AdventureCode.seasonPattern) != nil || lowered.hasPrefix("intro") { return .scenario }
        if lowered.contains("adventure path") { return .adventure }
        return .other
    }

    /// Series 2 quests are the "(Series 2)" ones, numbered 14 and up.
    private static func questKind(_ title: String) -> AdventureKind {
        if title.contains("Series 2") { return .questSeries2 }
        let number = title.firstMatch(of: AdventureCode.questPattern).flatMap { Int($0.1) } ?? 0
        return number >= 14 ? .questSeries2 : .questSeries1
    }

    // MARK: - Patterns

    // Regex is not Sendable, but these literals are never mutated, so sharing them is safe.

    nonisolated(unsafe) private static let summaryKindPattern =
        /^An? (?:Pathfinder|Starfinder)(?: Society)? (Scenario|Special|Quest|Bounty|Adventure)\b/
    /// How Warhorn starts the name of a standalone adventure, an Adventure Path volume and a first edition module.
    nonisolated(unsafe) private static let longAdventurePattern = /^(?:Adventure|AP|Mod)\b/
}

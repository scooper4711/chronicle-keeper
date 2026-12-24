import Foundation

/// Compares the names adventures go by, which the Sessions tab and a catalog spell differently.
public enum AdventureTitle {
    /// The title as the app shows it. paizo.com wrote Starfinder Society's first season out in full
    /// ("Starfinder Society Scenario #1-10: Rites of Rekindling"), where every other adventure starts at its code
    /// ("#6-03: …", "Special #6-99: …"); shown that way, it matches the rest (#201). Only for showing: what is
    /// stored and matched keeps paizo.com's title.
    public static func shown(_ title: String) -> String {
        title.replacing(/^Starfinder Society (?:Scenario )?(?=(?:Special )?#)/, with: "")
    }

    /// Whether two titles name one adventure: the same words, or one title's words inside the other's, as in
    /// "Adventure: Battle for Nova Rush" and "Starfinder Free RPG Day: Battle for Nova Rush". A short name has to
    /// match whole, so that "Abduction" isn't found inside a longer title.
    public static func isSameName(_ first: String, _ second: String) -> Bool {
        isSameKey(nameKey(first), nameKey(second))
    }

    /// The same, for two titles' name keys.
    public static func isSameKey(_ first: String, _ second: String) -> Bool {
        let keys = [first, second].sorted { $0.count < $1.count }
        guard !keys[0].isEmpty else { return false }
        return keys[0] == keys[1] || (keys[0].count >= shortestNameInsideAnother && keys[1].contains(keys[0]))
    }

    public static let shortestNameInsideAnother = 12

    /// The words that name the adventure, run together: "Intro to the Year of Battle’s Spark" on the Sessions tab
    /// and "#7-01: Intro: Year of Battle's Spark" in a catalog both become "yearofbattlesspark".
    public static func nameKey(_ title: String) -> String {
        let folded = withoutEvent(title).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacing(apostrophePattern, with: "")
            .replacing(seasonCodePattern, with: " ")
        let words = folded.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        return words.filter { !fillerWords.contains($0) }.joined()
    }

    /// The title without the event it was played at. The Sessions tab titles a convention's session "#2-00: The
    /// King in Thorns - [PaizoCon 2024] PFS(2ed) #2-00: The King in Thorns"; the event is no part of the
    /// adventure's name, and is never sent to a catalog.
    public static func withoutEvent(_ title: String) -> String {
        title.replacing(eventPattern, with: "")
    }

    /// Words that say what kind of product it is, or that one spelling has and another leaves out.
    private static let fillerWords: Set<String> = [
        "pathfinder", "starfinder", "society", "scenario", "adventure", "intro", "to", "the",
        "pfs", "pfs1", "pfs2", "sfs", "sfs1", "sfs2", "2ed"
    ]

    // Regex is not Sendable, but these literals are never mutated, so sharing them is safe.

    nonisolated(unsafe) private static let apostrophePattern = /['’]/
    /// "#7-01" or "7–01": the number is compared as the code, not as part of the name.
    nonisolated(unsafe) private static let seasonCodePattern = /#?\d+[-–]\d+/
    /// " - [PaizoCon 2024] …" to the end of the title.
    nonisolated(unsafe) private static let eventPattern = /\s+-\s+\[.*$/
}

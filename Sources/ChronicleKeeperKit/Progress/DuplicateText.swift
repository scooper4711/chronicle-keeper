import Foundation

/// The words that mark a second copy of a Chronicle the character already earned (R2.12), and what it doesn't count
/// for. Wherever the session's numbers show, so do these: a duplicate must never pass for a session that counts.
public enum DuplicateText {
    public static let badge = "Repeat"

    /// What the badge says in full, to VoiceOver and on a hover.
    public static let badgeHelp = "This character has already played this adventure. Contact Paizo to have this "
        + "session moved to another character or stricken from this one."

    /// The small line under a duplicate's title: "Already earned Mar 4, 2025 · doesn't count".
    public static func caption(_ duplicate: DuplicateCredit) -> String {
        "Already earned \(day(duplicate.earlierDate)) · doesn't count"
    }

    /// Why the session gives no XP, gold or access, for its details and the XP's help.
    public static func explanation(_ duplicate: DuplicateCredit) -> String {
        "This character has already played this adventure, on \(day(duplicate.earlierDate)). Contact Paizo to have "
            + "this session moved to another character or stricken from this one. Until then it gives no XP, gold, "
            + "access or rewards. \(rule)"
    }

    /// Under the gold field of a duplicate's ledger group.
    public static let goldNote = "Not counted: the character already earned this Chronicle."

    /// Under a purchase linked to a duplicate's Chronicle Sheet.
    public static func uncountedLink(_ link: AccessLink) -> String {
        "\(link.sourceDescription) is a repeat the character already earned, so it gives no access. Link the first "
            + "copy instead."
    }

    /// The Guide to Organized Play's rule, as it says it.
    static let rule = "Each character can only earn one copy of a Chronicle for any single adventure (Guide to "
        + "Organized Play, \"Replaying Adventures\")."

    private static func day(_ date: SessionDate) -> String {
        date.day.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "an undated session"
    }
}

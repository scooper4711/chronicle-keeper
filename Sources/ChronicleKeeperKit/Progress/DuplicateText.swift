import Foundation

/// The words for a repeat (R2.12): a session of an adventure the character already earned, which counts only when a
/// Replay covers it. Wherever the session's numbers show, so do these: a repeat must never pass for a session that
/// counts, nor a replayed one for a mistake.
public enum DuplicateText {
    public static let badge = "Repeat"

    /// What the repeat's badge says in full, to VoiceOver and on a hover.
    public static let badgeHelp = "This character has already played this adventure. It counts only if you used a "
        + "Replay on it."

    public static let replayBadge = "Replay"

    /// What the replay's badge says in full.
    public static let replayBadgeHelp = "A Replay lets this character earn this adventure's rewards again."

    /// The small line under the title: "Already played Mar 4, 2025 · needs a Replay", or "Replay of Mar 4, 2025".
    public static func caption(_ duplicate: DuplicateCredit, isReplayed: Bool) -> String {
        let day = day(duplicate.earlierDate)
        return isReplayed ? "Replay of \(day)" : "Already played \(day) · needs a Replay"
    }

    /// Why the session counts or doesn't, for its details and the XP's help.
    public static func explanation(_ duplicate: DuplicateCredit, isReplayed: Bool) -> String {
        let day = day(duplicate.earlierDate)
        if isReplayed {
            return "This character played this adventure before, on \(day). A Replay covers this session, so it "
                + "earns its rewards normally."
        }
        return "This character has already played this adventure, on \(day). It counts only if you used a Replay "
            + "(40 Achievement Points) on this session. Otherwise contact Paizo to have it moved to another "
            + "character or stricken from this one. Until then it gives no XP, gold, access or rewards."
    }

    /// The action that covers a repeat with a Replay, and the one that takes it off. Each starts with a verb, so
    /// that neither reads as saying whether a Replay was used.
    public static let useReplay = "Mark Replay Used"
    public static let removeReplay = "Remove Replay"

    /// Under the gold field of a repeat no Replay covers.
    public static let goldNote = "Not counted: a repeat without a Replay. Purchases can only be moved out or removed."

    /// Under a purchase linked to such a repeat's Chronicle Sheet.
    public static func uncountedLink(_ link: AccessLink) -> String {
        "\(link.sourceDescription) is a repeat without a Replay, so it gives no access. Link the first copy instead."
    }

    /// The warning before a sheet of an adventure the character already has is kept (R1.14): which session has it,
    /// and when.
    public static func alreadyEarned(_ earlier: SessionProgress) -> String {
        let title = earlier.session.adventure.shownTitle
        let when = earlier.session.isGameMaster ? "GM credit, \(day(earlier.date))" : "played \(day(earlier.date))"
        let which = earlier.isReported
            ? "paizo.com already lists \(title) for this character (\(when))."
            : "This character already has a chronicle sheet of \(title) (\(when)), not reported yet."
        return which + " A character can earn an adventure's Chronicle only once, unless a Replay covers this "
            + "session, so check the scenario number."
    }

    private static func day(_ date: SessionDate) -> String {
        date.day.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "an undated session"
    }
}

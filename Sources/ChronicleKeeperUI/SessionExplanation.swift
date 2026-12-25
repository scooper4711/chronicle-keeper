import ChronicleKeeperKit
import Foundation

/// A session's numbers spelled out, for the adventures table's help tags and the session's details.
enum SessionExplanation {
    /// Why a held Chronicle, or a pregen's, shows the level it does (R2.6, R2.13); empty when there's nothing to say.
    static func heldChronicle(_ progress: SessionProgress) -> String {
        if progress.countsBelowLevel { return belowLevel(progress) }
        if let pregen = progress.pregenLevel { return pregenNote(progress, pregen: pregen) }
        if let level = progress.waitsForLevel {
            return "The character was level \(progress.levelWhenPlayed) when this was played, below the "
                + "adventure's level range\(source(progress)). The Guide to Organized Play holds a Chronicle like "
                + "this until the character reaches level \(level). It applies then."
        }
        guard progress.isOutOfLevelRange else { return "" }
        if !progress.wasHeld {
            return "GM credit given to a 1st-level character, below the adventure's level range. The Guide to "
                + "Organized Play treats it as a pregen of the adventure's lowest level, which a 1st-level character "
                + "can apply at once, with gold as if at 1st level."
        }
        return "The character was level \(progress.levelWhenPlayed) when this was played, below the adventure's "
            + "level range\(source(progress)). The Guide to Organized Play held its Chronicle until the character "
            + "reached level \(progress.creditLevel), and it applied then."
    }

    /// The flag on a session the player lets count below its level, in words (Stephen, 2026-12-24).
    private static func belowLevel(_ progress: SessionProgress) -> String {
        let counted = "Counted at level \(progress.levelWhenPlayed), below "
        if progress.isOutOfLevelRange, let range = progress.levels {
            let source = progress.hasWarhornsLevels ? ", from Warhorn" : ""
            return counted + "this adventure's levels (\(range.shortText)\(source))."
        }
        return counted + "the pregen's level (\(progress.heldLevel ?? 1))."
    }

    /// Says that the levels are Warhorn's, where paizo.com gives none and the app doesn't have them itself (#202).
    private static func source(_ progress: SessionProgress) -> String {
        progress.hasWarhornsLevels ? " as Warhorn gives it" : ""
    }

    private static func pregenNote(_ progress: SessionProgress, pregen: Int) -> String {
        if let level = progress.waitsForLevel {
            return "Played as a level \(pregen) pregen. The Guide to Organized Play holds its Chronicle until the "
                + "character reaches level \(level). It applies then."
        }
        if progress.wasHeld {
            return "Played as a level \(pregen) pregen. The Guide to Organized Play held its Chronicle until the "
                + "character reached level \(progress.creditLevel), and it applied then."
        }
        guard progress.levelWhenPlayed == 1 else { return "" }
        return "Played as a level \(pregen) pregen and given to a 1st-level character: the Chronicle applies at "
            + "once, with gold as if at 1st level."
    }

    /// Why some XP didn't count, or that the XP is an estimate; empty when there is nothing to say.
    static func xp(_ progress: SessionProgress) -> String {
        if let duplicate = progress.duplicate, !progress.counts {
            return DuplicateText.explanation(duplicate, isReplayed: false)
        }
        if progress.waitsForLevel != nil { return "" }
        if progress.xpLost > 0 {
            return "\(XPText.of(progress.xpLost)) XP didn't count: the character's level can't pass this "
                + "adventure's own highest level (see the Guide to Organized Play's \"Applying Credit\")."
        }
        switch progress.xpSource {
        case .estimated: return "Estimated from the Achievement Points"
        case .chronicle: return "From the Chronicle Sheet"
        case .rules, .override: return ""
        }
    }
}

/// The lines of a session's details.
enum SessionFactText {
    /// "Scenario · Levels 1–4".
    static func adventure(_ progress: SessionProgress) -> String {
        let kind = progress.kind.displayName
        guard let range = progress.levels else { return kind }
        return "\(kind) · \(range.displayText)" + (progress.hasWarhornsLevels ? ", from Warhorn" : "")
    }

    static func level(_ progress: SessionProgress) -> String {
        if let level = progress.waitsForLevel {
            return "Waits for level \(level), played at level \(progress.levelWhenPlayed)"
        }
        let isMarked = (progress.isOutOfLevelRange || progress.wasHeld) && !progress.countsBelowLevel
        return isMarked
            ? "Credited at level \(progress.creditLevel), played at level \(progress.levelWhenPlayed)"
            : "Level \(progress.creditLevel) when played"
    }

    /// "4 XP awarded", with what was lost of it.
    static func xp(_ progress: SessionProgress) -> String {
        let awarded = "\(XPText.of(progress.xp)) XP awarded"
        guard progress.counts else { return "\(awarded), not counted" }
        if progress.waitsForLevel != nil { return "\(awarded), not counted yet" }
        return progress.xpLost > 0 ? "\(awarded), \(XPText.of(progress.xpLost)) lost" : awarded
    }

    /// "10 of 12 XP into level 3".
    static func progress(_ progress: SessionProgress, perLevel: Double) -> String {
        "\(XPText.of(progress.creditProgress)) of \(XPText.of(perLevel)) XP into level \(progress.creditLevel)"
    }

    /// "4 with Envoy's Alliance", or empty when the session gave none.
    static func reputation(_ session: PlayedSession) -> String {
        guard let earned = session.reputation else { return "" }
        return session.faction.isEmpty ? XPText.of(earned) : "\(XPText.of(earned)) with \(session.faction)"
    }

    /// "12 Achievement Points · 1 GM credit".
    static func points(_ points: SessionPoints) -> String {
        let earned = "\(XPText.of(points.achievementPoints)) Achievement Points"
        guard points.gmCredits > 0 else { return earned }
        return "\(earned) · \(XPText.of(points.gmCredits)) GM credit" + (points.gmCredits == 1 ? "" : "s")
    }

    /// "Lantern Fair 2026 · Event 1234, session 3", without the numbers for a session that has no event code, and
    /// "None" for one that has neither.
    static func event(_ session: PlayedSession) -> String {
        let numbers = session.eventCode.isEmpty ? "" : "Event \(session.eventCode), session \(session.sessionNumber)"
        let parts = [session.eventName, numbers].filter { !$0.isEmpty }
        return parts.isEmpty ? "None" : parts.joined(separator: " · ")
    }
}

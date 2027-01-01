import Foundation

/// Where a session's XP came from.
public enum XPSource: String, Hashable, Codable, Sendable {
    /// The Guide's value for the adventure's kind.
    case rules
    /// Worked out from the Achievement Points, because the kind didn't fix it.
    case estimated
    /// The user entered it.
    case override
    /// Read from the session's chronicle sheet (R2.11).
    case chronicle
}

/// What a session contributed to a character: its kind, track and XP, with where each came from.
public struct SessionProgress: Hashable, Sendable, Identifiable {
    public let session: PlayedSession
    /// When the session counts as played: paizo.com's date, or the last day of its convention where paizo.com gave
    /// none (see `EventDates`).
    public let date: SessionDate
    public let kind: AdventureKind
    public let track: Track
    public let trackSource: TrackSource
    public let xp: Double
    public let xpSource: XPSource
    /// The levels its adventure is for, as far as the reckoning knew them: every rule reads these, so that one
    /// reckoned with another table (the notice about new levels, #202) holds together.
    public internal(set) var levels: LevelRange?
    /// Whether the levels are from Warhorn, as neither paizo.com's description nor the app's own table has them.
    public internal(set) var hasWarhornsLevels = false
    /// The character's level at the start of the session: their starting level plus the XP of every earlier session,
    /// each on its own track.
    public internal(set) var levelWhenPlayed = 1
    /// Whether that level was below the adventure's level range (see "Applying Credit" in the Guide to Organized
    /// Play). The level is still shown, marked, rather than hidden.
    public var isOutOfLevelRange: Bool {
        guard counts, let range = levels else { return false }
        return levelWhenPlayed < range.lowest
    }
    /// The level the credit is treated as applied at: `levelWhenPlayed`, or, when that falls outside the
    /// adventure's level range, the nearest level inside it. A held Chronicle isn't applied until the character
    /// reaches the pregen's level (Applying Credit), and this is our best stand-in for that level without
    /// Paizo's own record of when each held Chronicle was actually applied.
    public internal(set) var creditLevel = 1
    /// How far into `creditLevel` the character was when this session's credit landed, in XP (0 for a held
    /// session that was never applied).
    public internal(set) var creditProgress = 0.0
    /// XP this session would have given that didn't count, because the character's level was already at, or
    /// would have risen past, this adventure's own highest level: "a character's level cannot exceed the level
    /// of any Chronicle applied to them" (Applying Credit). 0 when nothing was lost.
    public internal(set) var xpLost = 0.0
    /// The character's total banked XP through and including this session (after any loss above is subtracted).
    public internal(set) var totalXP = 0.0
    /// Where this session's credit falls in the order it was actually banked: sessions applied immediately keep
    /// their played order, but a held Chronicle (see `isOutOfLevelRange`) moves later, to when it was finally
    /// applied as part of a batch once the character caught up to it.
    public internal(set) var applyOrder = 0
    /// The Chronicle's number when somebody knows it (#308); nil when the app counts it.
    public internal(set) var knownNumber: Int?
    /// The Chronicle's number, known or counted; nil for a session that earned none.
    public internal(set) var chronicleNumber: Int?
    /// The number of the Chronicle this one was counted after only because of their numbers, or nil.
    public internal(set) var countedAfterNumber: Int?
    /// Set when the character had already earned this adventure's Chronicle (R2.12): a repeat. Unless a Replay
    /// covers it, its XP, gold, access and rewards don't count.
    public internal(set) var duplicate: DuplicateCredit?
    /// Whether the user covered this repeat with a Replay, which lets the character earn its rewards normally.
    public internal(set) var isReplayed = false
    /// The level of the pregen the session was played as (R2.13), or nil when the character played it.
    public internal(set) var pregenLevel: Int?
    /// The pregens' levels to offer for the session (R2.13): "Pregens are only 1/3/5" (Stephen, 2026-12-24). Another
    /// level marked before that was known still counts, so it stays on offer until the player picks a different one.
    /// Empty where there is nothing to choose, as for GM credit and first editions.
    public internal(set) var offeredPregenLevels: [Int] = []
    /// Whether the Guide lets a 1st-level character apply the credit at once below the range (R2.13).
    var isPregenCredit = false
    /// When the credit applies, should it reach the character below the level it waits for: the player's choice, or
    /// the default.
    var creditTiming = CreditTiming.held
    /// The level the credit waits for, or would have waited for had it not applied early; nil when the character had
    /// that level already.
    public internal(set) var heldLevel: Int?
    /// Whether the credit waited for the character to reach a level: below the adventure's range, or below the
    /// pregen's level (R2.6, R2.13).
    public internal(set) var wasHeld = false
    /// The level a held Chronicle still waits for, when the character hasn't reached it yet: nothing of it is
    /// credited so far, though `xpLost` holds its XP out of the totals until then. Nil once it applied.
    public internal(set) var waitsForLevel: Int?

    /// Whether the Guide's own choice for a 1st-level character is open: now, or held (R2.13).
    public var hasFirstLevelChoice: Bool { heldLevel != nil && isPregenCredit && levelWhenPlayed == 1 }

    /// Whether the credit counts below the level the Guide holds it for, because the player says so. The app says it
    /// in words wherever the session shows, for as long as it is so (Stephen, 2026-12-24).
    public var countsBelowLevel: Bool { heldLevel != nil && !wasHeld && !hasFirstLevelChoice }

    /// The level the gold field's hint is for (R5.2): the level played at, or a pregen's level; a pregen's
    /// Chronicle given at once to a 1st-level character awards gold as if at 1st level (R2.13). Held GM credit
    /// is for the level it applies at: "A GM's character receives credit for the level range they are in when the
    /// Chronicle is applied". One that counts below its level is for the character's level, as the Guide's own early
    /// case is.
    public var goldLevel: Int {
        if session.isGameMaster, wasHeld { return creditLevel }
        guard let pregenLevel, wasHeld || levelWhenPlayed > 1, !countsBelowLevel else { return levelWhenPlayed }
        return pregenLevel
    }

    /// The adventure's title with its levels after it, "#6-04: Return to the Grinding Grounds (3–7)", or the plain
    /// title when its levels aren't known.
    public var titleWithLevels: String {
        session.adventure.shownTitle + (levels.map { " (\($0.shortText))" } ?? "")
    }

    public var id: String { session.id }

    /// Whether paizo.com lists the session; false for one made from a chronicle sheet added ahead of it (R1.14).
    public var isReported: Bool { session.isReported }

    /// Whether the session's Chronicle counts: false for a repeat no Replay covers (R2.12).
    public var counts: Bool { duplicate == nil || isReplayed }
}

/// The user's corrections for one session.
public struct SessionOverride: Hashable, Codable, Sendable {
    public var track: Track?
    public var xp: Double?

    public init(track: Track? = nil, xp: Double? = nil) {
        self.track = track
        self.xp = xp
    }
}

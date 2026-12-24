import Foundation

/// When a Chronicle below the level it would wait for applies (R2.13).
public enum CreditTiming: String, Sendable, CaseIterable {
    /// At once if the character is at 1st level, with gold as if at 1st level, which the Guide allows for a pregen's
    /// Chronicle and for GM credit. Above 1st level it counts as no choice.
    case atOnce
    /// Once the character reaches the level, as the Guide says.
    case held
    /// At the character's level when it was played, by the player's word against the Guide's rule: the app may have
    /// the level wrong. It is flagged in words wherever it counts below the level (Stephen, 2026-12-24).
    case whenPlayed
}

extension CharacterWealth {
    /// The player's choice for a session, or nil when they made none or the file holds a value this version
    /// doesn't know (a later version's), which counts as no choice.
    public func creditTiming(of key: String) -> CreditTiming? {
        creditTimings[key].flatMap(CreditTiming.init(rawValue:))
    }

    /// Records the player's choice; it stays even when it equals the default, so a later change of default moves
    /// nobody who chose.
    public mutating func setCreditTiming(_ timing: CreditTiming, of key: String) {
        creditTimings[key] = timing.rawValue
    }
}

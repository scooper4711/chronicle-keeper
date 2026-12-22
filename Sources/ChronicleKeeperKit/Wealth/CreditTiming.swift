import Foundation

/// When a credit given to a 1st-level character below its adventure's range applies (R2.13): a pregen's Chronicle,
/// or GM credit, which the Guide treats as a pregen at the adventure's lowest level. The Guide lets the player
/// apply it at once, with gold as if at 1st level, or hold it until the character reaches that level.
public enum CreditTiming: String, Sendable, CaseIterable {
    case atOnce
    case held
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

import ChronicleKeeperKit
import Foundation

/// The notice's words.
extension LevelNotice {
    public var title: String { hasWaitingXP ? "Some XP Is Now Waiting" : "Some XP Counts Differently" }

    public var introduction: String {
        let known = "Chronicle Keeper now knows the levels of more adventures. "
        guard hasWaitingXP else { return known + "That changes how these count, as the Guide to Organized Play says." }
        return known + "You played these below their level, so their XP waits until your character reaches it, as the "
            + "Guide to Organized Play says."
    }

    /// What the player can do, a paragraph each.
    public var advice: [String] {
        hasWaitingXP ? [
            "Played with a pregen? Open the session and choose it under Played As.",
            "Was your character a higher level than shown here? Open the session and set Applies to When Played."
        ] : ["Open a session to see why, or to change it."]
    }
}

extension SessionChange {
    public var explanation: String {
        switch effect {
        case .waits(let level): "Held until level \(level)"
        case .loses(let xp): "\(XPText.of(xp)) XP no longer counts: it would pass the adventure's highest level"
        case .gains(let xp): "\(XPText.of(xp)) XP more counts now"
        case .dropsPregen(let level, let levels):
            "Marked as a level \(level) pregen, but this adventure is for \(levels.displayText.lowercased()). "
                + "The mark no longer counts."
        }
    }
}

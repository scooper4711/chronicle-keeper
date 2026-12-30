import ChronicleKeeperKit
import Foundation

/// The notice's words.
extension LevelNotice {
    public var title: String {
        if isEmpty { return "Nothing Left to Check" }
        return hasWaitingXP ? "Some XP Is Now Waiting" : "Some XP Counts Differently"
    }

    public var introduction: String {
        if isEmpty { return "Every session here counts as it did before." }
        let known = "Chronicle Keeper now knows the levels of more adventures. "
        guard hasWaitingXP else { return known + "These sessions now count as the Guide to Organized Play says." }
        return known + "These are for a higher level than your character had, so their XP waits until your character "
            + "reaches it, as the Guide to Organized Play says."
    }

    /// What the player can do, a paragraph each.
    public var advice: [String] {
        if isEmpty { return [] }
        guard hasWaitingXP else { return ["Open a session to see why, or to change it."] }
        return (canBePregens ? ["Played with a pregen? Open the session and choose it under Played As."] : [])
            + ["Was your character a higher level than shown here? Open the session and change Applies."]
    }
}

extension SessionChange {
    public var explanation: String {
        switch effect {
        case .waits(let level): "Held until level \(level)"
        // Said as a rule: the character can be above the levels already, when an earlier held Chronicle came first.
        case .loses(let xp):
            "\(XPText.of(xp)) XP no longer counts: this adventure can't take a character above its levels."
        case .gains(let xp): "\(XPText.of(xp)) XP more counts now"
        case .dropsPregen(let level, let levels, let waitsFor):
            "Marked as a level \(level) pregen, but this adventure is for \(levels.displayText.lowercased()), so "
                + "the mark no longer counts." + (offersPregens ? " You can choose another under Played As." : "")
                + (waitsFor.map { " Held until level \($0)." } ?? "")
        }
    }
}

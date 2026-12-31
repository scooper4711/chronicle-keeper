import ChronicleKeeperKit

/// The line under an adventure's title in the ledger (R5.16): the level it was played or credited at, and the level
/// it took the character to, which the purchases below it are checked against.
enum LedgerLevelText {
    /// Nil for GM credit that doesn't count: nobody played it, and it was credited nowhere.
    static func of(_ progress: SessionProgress, levelAfter: Int) -> String? {
        // A repeat no Replay covers gives nothing (R5.12), so it says only how it was played.
        guard progress.counts else { return played(progress).map { sentence([$0]) } }
        if let level = progress.waitsForLevel { return sentence([played(progress), "waits for level \(level)"]) }
        // The character sat at the table only when it wasn't a pregen or the GM's credit.
        let hasOwnLevel = progress.pregenLevel == nil && !progress.session.isGameMaster
        let isCreditedElsewhere = !hasOwnLevel || progress.creditLevel != progress.levelWhenPlayed
        return sentence([
            played(progress),
            isCreditedElsewhere ? "credited at level \(progress.creditLevel)" : nil,
            levelAfter > progress.creditLevel ? "reached level \(levelAfter)" : nil
        ])
    }

    /// Nil for GM credit, which nobody played this character for.
    private static func played(_ progress: SessionProgress) -> String? {
        if progress.session.isGameMaster { return nil }
        if let pregen = progress.pregenLevel { return "played as a level \(pregen) pregen" }
        return "played at level \(progress.levelWhenPlayed)"
    }

    private static func sentence(_ parts: [String?]) -> String {
        let text = parts.compactMap { $0 }.joined(separator: ", ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

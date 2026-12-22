import Foundation

/// Applies every session's XP in the order the Guide to Organized Play's "Applying Credit" rules give it, not
/// simply the order played:
///
/// - A session played within, or above, its adventure's own level range is applied immediately, in full, as
///   it's played ("Normally, Chronicles are applied as soon as they are issued").
/// - A session played *below* its adventure's range is held (queued, in the order played) until the character's
///   level reaches that range. Held sessions are then applied as a batch, in the order they were earned, each
///   capped so it can't carry the character's level past that specific adventure's own highest level: "a
///   character's level cannot exceed the level of any Chronicle applied to them, [so] any out-of-level
///   Chronicles applied are lost."
struct CreditApplier {
    private let rules: CampaignRules
    private let startingLevel: Int
    private let levelOf: (Double) -> CharacterLevel

    init(rules: CampaignRules, startingLevel: Int, levelOf: @escaping (Double) -> CharacterLevel) {
        self.rules = rules
        self.startingLevel = startingLevel
        self.levelOf = levelOf
    }

    /// `sessions` is oldest first; the result keeps that same position for every session (so the date order the
    /// caller expects is undisturbed), even though a held session's credit lands later, out of turn. Each
    /// session's `applyOrder` records when its credit actually landed.
    func apply(to sessions: [SessionProgress]) -> [SessionProgress] {
        var resolved = [SessionProgress?](repeating: nil, count: sessions.count)
        var held: [(index: Int, session: SessionProgress)] = []
        var bankedXP = 0.0
        var order = 0

        for (index, session) in sessions.enumerated() {
            let before = levelOf(bankedXP)
            let range = AdventureClassifier.levelRange(of: session.session.adventure)
            if !session.counts {
                order += 1
                resolved[index] = notCounted(session, before: before, order: order, bankedXP: bankedXP)
            } else if let level = holdLevel(of: session, before: before), before.level < level {
                held.append((index, holding(session, before: before)))
            } else {
                order += 1
                resolved[index] = applyImmediately(session, before: before, order: order, bankedXP: &bankedXP)
            }
            while let next = held.first, isEligible(next.session, bankedXP: bankedXP) {
                held.removeFirst()
                order += 1
                resolved[next.index] = applyHeld(next.session, order: order, bankedXP: &bankedXP)
            }
        }
        for leftover in held {
            order += 1
            resolved[leftover.index] = neverReached(leftover.session, order: order, bankedXP: bankedXP)
        }
        return resolved.compactMap { $0 }
    }

    private func isEligible(_ session: SessionProgress, bankedXP: Double) -> Bool {
        guard let level = holdLevel(of: session, before: nil) else { return true }
        return levelOf(bankedXP).level >= level
    }

    /// The level a session's credit waits for: the adventure's lowest, or a pregen's level when higher (R2.13).
    /// A pregen's Chronicle given to a 1st-level character applies at once; nil when nothing is waited for.
    private func holdLevel(of session: SessionProgress, before: CharacterLevel?) -> Int? {
        guard let range = AdventureClassifier.levelRange(of: session.session.adventure) else { return nil }
        guard let pregen = session.pregenLevel else { return range.lowest }
        if before?.level == 1 { return nil }
        return max(pregen, range.lowest)
    }

    private func holding(_ session: SessionProgress, before: CharacterLevel) -> SessionProgress {
        var session = session
        session.levelWhenPlayed = before.level
        let range = AdventureClassifier.levelRange(of: session.session.adventure)
        session.isOutOfLevelRange = range.map { before.level < $0.lowest } ?? false
        session.wasHeld = true
        return session
    }

    private func applyImmediately(
        _ session: SessionProgress, before: CharacterLevel, order: Int, bankedXP: inout Double
    ) -> SessionProgress {
        var session = session
        session.levelWhenPlayed = before.level
        // Only a pregen's Chronicle given to a 1st-level character applies at once below the range (R2.13).
        let range = AdventureClassifier.levelRange(of: session.session.adventure)
        session.isOutOfLevelRange = range.map { before.level < $0.lowest } ?? false
        setCreditedAt(&session, before)
        bankedXP += session.xp
        session.totalXP = bankedXP
        session.applyOrder = order
        return session
    }

    /// Applies one held session now that the character has caught up to its range, capping it at the adventure's
    /// own highest level: the excess, if any, is lost. The credited level and progress are where the character
    /// was walking in, before this session's own XP is added, not where it leaves them.
    private func applyHeld(_ session: SessionProgress, order: Int, bankedXP: inout Double) -> SessionProgress {
        var session = session
        setCreditedAt(&session, levelOf(bankedXP))
        guard let range = AdventureClassifier.levelRange(of: session.session.adventure) else {
            bankedXP += session.xp
            session.totalXP = bankedXP
            session.applyOrder = order
            return session
        }
        let start = rules.startingLevel(startingLevel)
        let ceiling = Double(range.highest + 1 - start) * rules.xpPerLevel - Self.levelCapEpsilon
        let applied = max(0, min(session.xp, ceiling - bankedXP))
        session.xpLost = session.xp - applied
        bankedXP += applied
        session.totalXP = bankedXP
        session.applyOrder = order
        return session
    }

    /// A second copy of a Chronicle the character already earned (R2.12): none of its XP is banked.
    private func notCounted(
        _ session: SessionProgress, before: CharacterLevel, order: Int, bankedXP: Double
    ) -> SessionProgress {
        var session = session
        session.levelWhenPlayed = before.level
        setCreditedAt(&session, before)
        session.xpLost = session.xp
        session.totalXP = bankedXP
        session.applyOrder = order
        return session
    }

    /// A held session the character hasn't caught up to yet: its credit isn't banked, and waits for that level.
    private func neverReached(_ session: SessionProgress, order: Int, bankedXP: Double) -> SessionProgress {
        var session = session
        if let level = holdLevel(of: session, before: nil) {
            session.creditLevel = level
            session.waitsForLevel = level
        }
        session.xpLost = session.xp
        session.totalXP = bankedXP
        session.applyOrder = order
        return session
    }

    private func setCreditedAt(_ session: inout SessionProgress, _ level: CharacterLevel) {
        session.creditLevel = level.level
        session.creditProgress = level.xpIntoLevel
    }

    /// Comfortably smaller than the smallest XP award (a slow-track quest's half point), so the ceiling above
    /// excludes the next level's first XP value without excluding any real award just below it.
    private static let levelCapEpsilon = 0.000_001
}

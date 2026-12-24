import Foundation

/// Applies every session's XP in the order the Guide to Organized Play's "Applying Credit" rules give it, not
/// simply the order played:
///
/// - A session played within, or above, its adventure's own level range is applied immediately, in full, as
///   it's played ("Normally, Chronicles are applied as soon as they are issued").
/// - A session played *below* its adventure's range is held, unless the player lets it count when played (R2.13):
///   queued, in the order played, until the character's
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
            if !session.counts {
                order += 1
                resolved[index] = notCounted(session, before: before, order: order, bankedXP: bankedXP)
            } else if waits(session, before: before) {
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
        levelOf(bankedXP).level >= session.heldLevel ?? 0
    }

    /// Whether the credit waits: the character is below its level, and neither the player nor, for a 1st-level
    /// character, the Guide applies it early (R2.13).
    private func waits(_ session: SessionProgress, before: CharacterLevel) -> Bool {
        let isAppliedByTheGuide = before.level == 1 && session.isPregenCredit && session.creditTiming == .atOnce
        return heldLevel(of: session, before: before) != nil && session.creditTiming != .whenPlayed
            && !isAppliedByTheGuide
    }

    /// The level a session's credit waits for: the adventure's lowest, or a pregen's level when higher (R2.13) or
    /// when the adventure's levels aren't known (#265). Nil when the character has it already.
    private func heldLevel(of session: SessionProgress, before: CharacterLevel) -> Int? {
        let lowest = AdventureClassifier.levelRange(of: session.session.adventure)?.lowest
        return [lowest, session.pregenLevel].compactMap { $0 }.max().flatMap { $0 > before.level ? $0 : nil }
    }

    private func holding(_ session: SessionProgress, before: CharacterLevel) -> SessionProgress {
        var session = session
        session.levelWhenPlayed = before.level
        session.heldLevel = heldLevel(of: session, before: before)
        session.wasHeld = true
        return session
    }

    private func applyImmediately(
        _ session: SessionProgress, before: CharacterLevel, order: Int, bankedXP: inout Double
    ) -> SessionProgress {
        var session = session
        session.levelWhenPlayed = before.level
        session.heldLevel = heldLevel(of: session, before: before)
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
        let start = rules.startingLevel(startingLevel)
        // Without known levels there is no cap (#265).
        let ceiling = AdventureClassifier.levelRange(of: session.session.adventure).map { range in
            Double(range.highest + 1 - start) * rules.xpPerLevel - Self.levelCapEpsilon
        }
        let applied = max(0, min(session.xp, (ceiling ?? .infinity) - bankedXP))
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
        session.creditLevel = session.heldLevel ?? session.creditLevel
        session.waitsForLevel = session.heldLevel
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

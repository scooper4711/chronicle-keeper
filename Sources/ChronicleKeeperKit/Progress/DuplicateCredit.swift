import Foundation

/// A session whose character had already earned its adventure's Chronicle (R2.12): "Each character can only earn one
/// copy of a Chronicle for any single adventure" (Guide to Organized Play, "Replaying Adventures"), GM credit
/// included, whatever the adventure. paizo.com accepts the second copy anyway. It names the session that counts.
public struct DuplicateCredit: Hashable, Sendable {
    /// The session that earned the Chronicle first.
    public let earlierSessionID: String
    /// When that session counts as played.
    public let earlierDate: SessionDate
}

/// Finds a character's duplicate credits.
enum DuplicateCredits {
    /// The sessions, oldest first, each later copy of an adventure marked with the first one, and as replayed when
    /// `replays` says a Replay covers it. A dated session comes ahead of an undated one, which sorts as the oldest
    /// only for want of a date.
    static func mark(_ oldestFirst: [SessionProgress], replays: [String: Bool] = [:]) -> [SessionProgress] {
        let dated = oldestFirst.indices.filter { oldestFirst[$0].date.day != nil }
        let undated = oldestFirst.indices.filter { oldestFirst[$0].date.day == nil }
        var marked = oldestFirst
        var firsts: [SessionProgress] = []
        for index in dated + undated {
            let progress = oldestFirst[index]
            if let earlier = firsts.first(where: { isSameAdventure(progress, $0) }) {
                marked[index].duplicate = DuplicateCredit(earlierSessionID: earlier.id, earlierDate: earlier.date)
                marked[index].isReplayed = replays[progress.session.keyWithinCharacter] == true
            } else {
                firsts.append(progress)
            }
        }
        return marked
    }

    /// The same product, code or name, as "Who can play…?" matches them (`AdventureEntry.isSameAdventure`).
    private static func isSameAdventure(_ first: SessionProgress, _ second: SessionProgress) -> Bool {
        first.session.adventureEntry.isSameAdventure(as: second.session.adventureEntry)
    }
}

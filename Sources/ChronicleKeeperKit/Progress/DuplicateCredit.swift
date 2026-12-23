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
    /// only for want of a date. The same code or name is the same adventure, as "Who can play…?" matches them. Each
    /// session's entry is made once: making one for every pair took seconds on a long history (#135).
    static func mark(_ oldestFirst: [SessionProgress], replays: [String: Bool] = [:]) -> [SessionProgress] {
        let dated = oldestFirst.indices.filter { oldestFirst[$0].date.day != nil }
        let undated = oldestFirst.indices.filter { oldestFirst[$0].date.day == nil }
        var marked = oldestFirst
        var firsts: [(entry: AdventureEntry, progress: SessionProgress)] = []
        for index in dated + undated {
            let progress = oldestFirst[index]
            let entry = progress.session.adventureEntry
            if let earlier = firsts.first(where: { entry.isSameAdventure(as: $0.entry) })?.progress {
                marked[index].duplicate = DuplicateCredit(earlierSessionID: earlier.id, earlierDate: earlier.date)
                marked[index].isReplayed = replays[progress.session.keyWithinCharacter] == true
            } else {
                firsts.append((entry, progress))
            }
        }
        return marked
    }
}

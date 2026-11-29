import Foundation

/// A session whose character had already earned its adventure's Chronicle (R2.12): "Each character can only earn one
/// copy of a Chronicle for any single adventure" (Guide to Organized Play, "Replaying Adventures"), GM credit
/// included. paizo.com accepts the second copy anyway. It names the session that counts instead.
public struct DuplicateCredit: Hashable, Sendable {
    /// The session that earned the Chronicle first.
    public let earlierSessionID: String
    /// When that session counts as played.
    public let earlierDate: SessionDate
}

/// Finds a character's duplicate credits. Intros are the exception: a character can earn theirs any number of times.
enum DuplicateCredits {
    /// The sessions, oldest first, each later copy of an adventure marked with the first one.
    static func mark(_ oldestFirst: [SessionProgress]) -> [SessionProgress] {
        var first: [String: SessionProgress] = [:]
        return oldestFirst.map { progress in
            guard let key = key(of: progress.session.adventure) else { return progress }
            guard let earlier = first[key] else {
                first[key] = progress
                return progress
            }
            var marked = progress
            marked.duplicate = DuplicateCredit(earlierSessionID: earlier.id, earlierDate: earlier.date)
            return marked
        }
    }

    /// What tells one adventure from another within a character's campaign: its code ("6-08", "Quest 14"), or the
    /// words of its name when it has none. Nil for an intro, and for a title with nothing to go by.
    static func key(of adventure: AdventureReference) -> String? {
        guard !isIntro(adventure) else { return nil }
        if let code = AdventureClassifier.code(of: adventure) { return "code:\(code)" }
        let name = AdventureTitle.nameKey(adventure.title)
        return name.isEmpty ? nil : "name:\(name)"
    }

    /// "Intro to the Year of Battle's Spark", "#7-01: Intro: Year of Battle's Spark" or "Intro 1: The Second
    /// Confirmation", but not "Necessary Introductions".
    static func isIntro(_ adventure: AdventureReference) -> Bool {
        AdventureTitle.withoutEvent(adventure.title).contains(introPattern)
    }

    // Regex is not Sendable, but this literal is never mutated, so sharing it is safe.
    nonisolated(unsafe) private static let introPattern = /\bIntro\b/
}

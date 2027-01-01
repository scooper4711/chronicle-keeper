import Foundation

/// A session whose number paizo.com writes with commas, and what the user kept for it before #116, when that number
/// read as 0 and the data was filed under "event#0".
package struct NumberedSession: Hashable, Sendable {
    /// Where the data is filed: "event#0".
    package let from: String
    /// The session, with its number read in full.
    package let session: PlayedSession
}

/// Finds the data a character filed under "event#0" that belongs to a session with a long number (#116). Only one
/// clear case moves: the character lists no session at "event#0" any longer, exactly one of its sessions in that
/// event has a number of 1,000 or more, and nothing is filed under that session's own key yet.
package enum NumberedSessions {
    package static func find(in record: CharacterRecord) -> [NumberedSession] {
        let sessions = record.sessions.map(\.session).filter(\.isReported)
        let listed = Set(sessions.map(\.keyWithinCharacter))
        let candidates = Dictionary(grouping: sessions.filter { $0.keyReadAsZero != nil }) { $0.keyReadAsZero ?? "" }
        return candidates.keys.sorted().compactMap { key in
            guard let owners = candidates[key], owners.count == 1, let session = owners.first,
                  !listed.contains(key), holds(key, record.settings),
                  !holds(session.keyWithinCharacter, record.settings) else { return nil }
            return NumberedSession(from: key, session: session)
        }
    }

    /// Whether anything is filed under a key: a sheet, gold, a correction, a Replay or a purchase after it.
    private static func holds(_ key: String, _ settings: CharacterSettings) -> Bool {
        settings.reportedSessionKeys.contains(key) || settings.wealth.purchaseCount(after: key) > 0
    }
}

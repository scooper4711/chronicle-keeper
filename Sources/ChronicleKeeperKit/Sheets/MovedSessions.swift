import Foundation

/// A session paizo.com moved to another of the user's characters, after a report for the wrong character was
/// corrected (#55). What the user kept for it is filed under the old character by event and session number, and one
/// player has one character in a session, so that key alone says it is the same session.
public struct MovedSession: Hashable, Sendable {
    /// The session's event and session number (`PlayedSession.keyWithinCharacter`).
    public let key: String
    /// The character the user's data for it is filed under.
    public let from: String
    /// The session, as paizo.com now lists it.
    public let session: PlayedSession
    /// The character paizo.com now lists it for.
    public let to: String
}

/// Finds the moved sessions: a key a character kept something for, which it no longer lists, and which another of
/// the user's characters now does.
package enum MovedSessions {
    package static func find(in characters: [CharacterRecord]) -> [MovedSession] {
        let owners = listers(of: characters)
        return characters.flatMap { record -> [MovedSession] in
            let own = Set(record.sessions.map(\.session.keyWithinCharacter))
            return record.settings.reportedSessionKeys.subtracting(own).sorted().compactMap { key in
                // "event#0" isn't one session: before #116 every long number read as 0 (`NumberedSessions`).
                guard !key.hasSuffix("#0"), let owner = owners[key], owner.number != record.id else { return nil }
                return MovedSession(key: key, from: record.id, session: owner.session, to: owner.number)
            }
        }
    }

    /// Who lists each reported session, by its key.
    private static func listers(
        of characters: [CharacterRecord]
    ) -> [String: (number: String, session: PlayedSession)] {
        let listed = characters.flatMap { record in
            record.sessions.map(\.session).filter(\.isReported).map { (key: $0.keyWithinCharacter, record.id, $0) }
        }
        return Dictionary(listed.map { ($0.key, (number: $0.1, session: $0.2)) }) { first, _ in first }
    }
}

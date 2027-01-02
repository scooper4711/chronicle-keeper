import ChronicleKeeperKit
import Foundation

/// Replays (R2.12): the user says which repeats a Replay covers, as paizo.com shows Replays only as a count.
extension CharacterStore {
    /// Covers a repeat with a Replay, so it counts normally.
    public func useReplay(for session: PlayedSession, characterNumber: String) {
        update(characterNumber) { $0.wealth.replays[session.keyWithinCharacter] = true }
    }

    /// Takes the Replay off a repeat, which then counts for nothing again.
    public func removeReplay(from session: PlayedSession, characterNumber: String) {
        update(characterNumber) { $0.wealth.replays[session.keyWithinCharacter] = nil }
    }
}

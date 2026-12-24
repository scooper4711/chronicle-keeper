import ChronicleKeeperKit
import Foundation

/// The smallest difference in XP that tells: the cap at an adventure's highest level takes a hair less than a whole
/// number, and a slow-track quest gives half a point.
private let leastXP = 0.1

/// What changed for the player's characters when the app learned the levels of more adventures (#202): which sessions
/// count differently, and what that does to each character. It only tells; the choices are on each session's page.
///
/// It compares two whole reckonings and reads only what each one wrote on its sessions, never a session's own levels,
/// so what follows from another session's change is found too.
public struct LevelNotice: Equatable, Sendable {
    /// Whom the changes are for, in the roster's order.
    public let characters: [CharacterChange]

    /// `before` is reckoned without the table of levels, `now` with it, from the same sessions and settings.
    public init(before: CharacterRoster, now: CharacterRoster) {
        let earlier = Dictionary(before.characters.map { ($0.id, $0) }) { first, _ in first }
        characters = now.characters.compactMap { record in
            earlier[record.id].flatMap { CharacterChange(before: $0, now: record) }
        }
    }

    public var isEmpty: Bool { characters.isEmpty }

    /// Whether any XP waits that counted before, which the title and the introduction are about.
    public var hasWaitingXP: Bool {
        characters.contains { $0.sessions.contains(where: \.waitsNow) }
    }

    /// Whether any of the XP that waits can be a pregen's, by what its session's page offers.
    var canBePregens: Bool {
        characters.contains { $0.sessions.contains { $0.waitsNow && $0.offersPregens } }
    }
}

/// One character's part of the notice.
public struct CharacterChange: Equatable, Sendable, Identifiable {
    public let id: CharacterRecord.ID
    public let name: String
    /// "now level 2 instead of 3" or "now 4 XP less"; nil when the total is what it was.
    public let total: String?
    /// The sessions that count differently, newest first.
    public let sessions: [SessionChange]

    /// Nil when nothing the player should know changed.
    init?(before: CharacterRecord, now: CharacterRecord) {
        let earlier = Dictionary(before.sessions.map { ($0.id, $0) }) { first, _ in first }
        sessions = now.sessions.compactMap { progress in
            earlier[progress.id].flatMap { SessionChange(before: $0, now: progress) }
        }
        guard !sessions.isEmpty else { return nil }
        id = now.id
        name = now.name
        total = Self.total(from: before.level, to: now.level)
    }

    private static func total(from before: CharacterLevel, to now: CharacterLevel) -> String? {
        if before.level != now.level { return "now level \(now.level) instead of \(before.level)" }
        guard abs(before.xp - now.xp) > leastXP else { return nil }
        return "now \(XPText.of(abs(before.xp - now.xp))) XP \(now.xp < before.xp ? "less" : "more")"
    }
}

/// One session that counts differently.
public struct SessionChange: Equatable, Sendable, Identifiable {
    public enum Effect: Equatable, Sendable {
        /// Its XP counted, and now waits for this level.
        case waits(level: Int)
        /// More of its XP is lost to the adventure's highest level.
        case loses(xp: Double)
        /// More of its XP counts, as another session of the character changed.
        case gains(xp: Double)
        /// The pregen it is marked with isn't one of the adventure's levels, so the mark does nothing. Without it, the
        /// XP can wait for a level where it didn't before.
        case dropsPregen(level: Int, levels: LevelRange, waitsFor: Int?)
    }

    public let id: SessionProgress.ID
    /// The adventure's title with its levels.
    public let title: String
    public let effect: Effect
    /// Whether its page has Played As, which it hasn't for GM credit, nor where no pregen fits the levels.
    let offersPregens: Bool

    /// Whether its XP waits now and didn't before.
    var waitsNow: Bool {
        switch effect {
        case .waits: true
        case .dropsPregen(_, _, let level): level != nil
        case .loses, .gains: false
        }
    }

    init?(before: SessionProgress, now: SessionProgress) {
        guard let effect = Self.effect(before, now) else { return nil }
        id = now.id
        let levels = now.levels.map { " (\($0.shortText))" } ?? ""
        title = now.session.adventure.shownTitle + levels
        self.effect = effect
        offersPregens = !now.offeredPregenLevels.isEmpty
    }

    private static func effect(_ before: SessionProgress, _ now: SessionProgress) -> Effect? {
        // First: it says why the session counts as it does now, and what to do about it.
        if let pregen = before.pregenLevel, now.pregenLevel == nil, let levels = now.levels {
            let level = before.waitsForLevel == nil ? now.waitsForLevel : nil
            return .dropsPregen(level: pregen, levels: levels, waitsFor: level)
        }
        let lost = now.xpLost - before.xpLost
        if lost > leastXP { return now.waitsForLevel.map { .waits(level: $0) } ?? .loses(xp: lost) }
        return lost < -leastXP ? .gains(xp: -lost) : nil
    }
}

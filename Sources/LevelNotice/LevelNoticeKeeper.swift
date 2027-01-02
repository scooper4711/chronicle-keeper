import ChronicleKeeperAccount
import ChronicleKeeperKit
import Foundation
import Observation
import PublishedAdventures

/// Decides whether the notice about new levels is due: once on each device, for a player whose account the app had
/// before it knew those levels.
@MainActor
@Observable
public final class LevelNoticeKeeper {
    /// Where the device remembers that the notice was shown, or that there was nothing to show.
    public struct Mark {
        let isSet: () -> Bool
        let set: () -> Void

        public init(isSet: @escaping () -> Bool, set: @escaping () -> Void) {
            self.isSet = isSet
            self.set = set
        }
    }

    /// Whether it is for the demo account, which shows it only when a UI test asks.
    public let isForDemo: Bool

    private let mark: Mark
    /// Whether this device had no account at launch: then nothing changed for the player.
    private let isNewInstall: Bool

    public init(mark: Mark, isNewInstall: Bool, isForDemo: Bool = false) {
        self.mark = mark
        self.isNewInstall = isNewInstall
        self.isForDemo = isForDemo
    }

    /// Whether this device still has to look: false for good once the mark is set.
    public var isDue: Bool { !mark.isSet() }

    /// The notice to show for this account; nil when none is due. Without the player's own settings, their choices are
    /// missing from the comparison, so it waits for a launch that can read them.
    public func notice(for store: CharacterStore) -> LevelNotice? {
        guard isDue, store.canSaveSettings, store.lastRefresh != nil else { return nil }
        let found = LevelNotice(for: store)
        guard isNewInstall || found.isEmpty else { return found }
        mark.set()
        return nil
    }

    /// The notice is on the screen. Not sooner: a sheet asked for while another is open may never come.
    public func appeared() { mark.set() }
}

extension LevelNotice {
    /// Compares the account as it is with how the app reckoned it before it shipped with levels: from paizo.com's
    /// descriptions alone.
    @MainActor
    public init(for store: CharacterStore) {
        let before = CharacterRoster(
            summaries: store.snapshot?.characters ?? [], sessions: store.snapshot?.sessions ?? [],
            settings: store.allSettings, table: .empty)
        self.init(before: before, now: store.roster)
    }
}

extension LevelNoticeKeeper.Mark {
    /// Remembered in the device's own defaults, which don't sync.
    public static func kept(in defaults: UserDefaults = .standard, key: String = "sawLevelNotice") -> Self {
        Self { defaults.bool(forKey: key) } set: { defaults.set(true, forKey: key) }
    }
}

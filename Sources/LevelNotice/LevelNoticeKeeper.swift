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

    /// The notice to show, until the player closes it.
    public private(set) var notice: LevelNotice?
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

    /// Compares the account with and without the levels. Without the player's own settings, their choices are missing
    /// from the comparison, so it waits for a launch that can read them.
    public func look(at store: CharacterStore) {
        guard isDue, notice == nil, store.canSaveSettings, store.lastRefresh != nil else { return }
        let found = LevelNotice(before: store.rosterFromDescriptions(), now: store.roster)
        if isNewInstall || found.isEmpty { mark.set() } else { notice = found }
    }

    /// The notice is on the screen. Not sooner: a sheet asked for while another is open may never come.
    public func appeared() { mark.set() }

    public func close() { notice = nil }
}

extension CharacterStore {
    /// The characters as reckoned before the app shipped with levels: from paizo.com's descriptions alone.
    func rosterFromDescriptions() -> CharacterRoster {
        CharacterRoster(
            summaries: snapshot?.characters ?? [], sessions: snapshot?.sessions ?? [], settings: allSettings,
            table: .empty)
    }
}

extension LevelNoticeKeeper.Mark {
    /// Remembered in the device's own defaults, which don't sync.
    public static func kept(in defaults: UserDefaults = .standard, key: String = "sawLevelNotice") -> Self {
        Self { defaults.bool(forKey: key) } set: { defaults.set(true, forKey: key) }
    }
}

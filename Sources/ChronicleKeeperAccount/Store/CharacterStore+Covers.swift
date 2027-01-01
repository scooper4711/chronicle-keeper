import ChronicleKeeperKit
import Foundation
import PublishedAdventures

/// Covers of the adventures in the sessions, and the levels of those newer than the app's own table (#202): looked up
/// after the account is read, and saved with it.
extension CharacterStore {
    /// Starts looking covers up, beginning with the adventures of the account that is already saved, and waits for
    /// that pass.
    public func useCoverFinder(_ finder: CoverFinder) async {
        coverFinder = finder
        startCoverPass()
        nameUnreportedSheets()
        await waitForCovers()
    }

    /// Waits for the cover pass under way, if there is one.
    func waitForCovers() async {
        await coverPass?.value
    }

    /// Where the cover of a session's adventure is, once it has been looked up.
    public func cover(of session: PlayedSession) -> URL? {
        snapshot?.covers[session.adventureEntry.id]
    }

    /// The covers saved with the account, by adventure.
    public var covers: [String: URL] { snapshot?.covers ?? [:] }

    /// Looks up the cover of each adventure in the sessions that has none yet, and the levels of each numbered one the
    /// app doesn't know them of, and saves them with the account. The levels are asked for again each time, so that a
    /// correction arrives, as is a numbered adventure the catalog doesn't have.
    /// One pass runs at a time; adventures that are new while it runs wait for the next refresh.
    func startCoverPass() {
        guard let finder = coverFinder, coverPass == nil else { return }
        let adventures = Array(adventuresToLookUp().prefix(Self.coversPerPass))
        guard !adventures.isEmpty else { return }
        coverPass = Task {
            keep(await finder.facts(of: adventures))
        }
    }

    /// Adds what a pass found to the account as it is now, which loading it again during the pass may have
    /// replaced, and saves them. A pass that signing out canceled keeps nothing.
    private func keep(_ found: AdventureFacts) {
        guard !Task.isCancelled else { return }
        coverPass = nil
        guard var current = snapshot else { return }
        let levels = current.learnedLevels.corrected(by: found.levels)
        let hasNewLevels = levels != current.learnedLevels
        guard hasNewLevels || !found.covers.isEmpty else { return }
        current.covers.merge(found.covers) { _, new in new }
        current.learnedLevels = levels
        snapshot = current
        attempt { try repository.saveSnapshot(current) }
        if hasNewLevels { rebuild() }
    }

    /// The adventures one pass asks for at most, so that a long history doesn't use up the requests the catalog
    /// allows an address in a few minutes; the rest follow on later refreshes.
    static let coversPerPass = 100

    /// Those without a cover first: the ones asked for again at each pass must not keep them waiting.
    private func adventuresToLookUp() -> [AdventureEntry] {
        let covers = covers
        var asked = Set<String>()
        let played = (snapshot?.sessions ?? []).map(\.adventureEntry)
        let coverless = played.filter { covers[$0.id] == nil }
        return (coverless + played.filter(CoverFinder.asksForLevels)).filter { asked.insert($0.id).inserted }
    }
}

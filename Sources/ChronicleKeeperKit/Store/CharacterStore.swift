import Foundation
import Observation

/// What the app shows: the roster, built from the saved site data and the user's settings.
@MainActor
@Observable
public final class CharacterStore {
    public private(set) var roster = CharacterRoster(summaries: [], sessions: [])
    public private(set) var lastRefresh: Date?
    public private(set) var isRefreshing = false
    public internal(set) var errorMessage: String?
    /// Each boon's PDF that is in the boon library.
    public internal(set) var boonFiles: [Boon.ID: URL] = [:]
    /// Boons paizo.com wouldn't hand over as a PDF yet.
    public internal(set) var unavailableBoons: Set<Boon.ID> = []
    /// How far the boon downloads have come; nil when none are under way (R1.7).
    public internal(set) var boonDownload: BoonDownloadCount?
    /// The boon downloads under way, after a refresh and apart from it, which signing out stops.
    var boonFetch: Task<Void, Never>?
    /// A refresh came during the boon downloads, so the run looks for boons that are still missing when it ends.
    var boonsToRecheck = false
    public var isDownloadingBoons: Bool { boonFetch != nil }
    /// Where boon PDFs are kept and where they come from; nil until the app has looked up iCloud.
    public internal(set) var boonDownloads: BoonDownloads?
    /// Each session's chronicle PDF that is in the chronicle library, keyed by the session's own ID.
    public internal(set) var chronicleFiles: [String: URL] = [:]
    /// Each character's sheet kept as a file (R3.3), by character number; a character with a link has none.
    public internal(set) var characterSheetFiles: [String: CharacterSheetFile] = [:]
    /// Where chronicle PDFs are kept; nil until the app has looked up iCloud.
    public internal(set) var chronicleLibrary: ChronicleLibrary?
    /// Reads chronicle sheets (R1.10); tests give it a stand-in for text recognition.
    public var sheetReader = SheetReader()

    /// The player's Organized Play ID card, trimmed to the card; nil before a refresh has read one.
    public internal(set) var cardPDF: Data?
    /// What the card's button calls it: "Venture-Captain", "Organized Play"; nil before a refresh has read one.
    public var cardTitle: String? { snapshot?.card?.title }
    var cardSource: OrganizedPlayCardSource?
    /// How far a refresh has read paizo.com (R1.18); nil for an account that reads nothing, such as the demo.
    public internal(set) var refreshProgress: RefreshProgress?
    /// Grows with each sign-out, so work that was waiting on the network when the user signed out saves nothing of
    /// the account it read: the files it would write are the ones signing out removed.
    var signOuts = 0

    /// What each character may claim of the free rewards, by character number (see `CharacterStore+Rewards`).
    public internal(set) var claimableRewards: [String: [ClaimableReward]] = [:]
    var rewardSource: RewardCatalogSource?
    var rewardCatalog: RewardCatalog?
    var rewardEligibility: RewardEligibility?
    var rewardFetch: Task<Void, Never>?

    /// Looks covers up; nil for an account that has none to find, such as the demo.
    private(set) var coverFinder: CoverFinder?
    /// The cover pass under way, which signing out stops.
    private(set) var coverPass: Task<Void, Never>?
    /// The lookup of unreported sheets' adventures under way (see `CharacterStore+Unreported`).
    var namingPass: Task<Void, Never>?

    let repository: CharacterRepository
    private let fetchAccount: @Sendable () async throws -> AccountSnapshot
    public internal(set) var snapshot: AccountSnapshot?
    private var settings: [String: CharacterSettings] = [:]
    /// Why the user's settings couldn't be read, or nil when they were (see `loadSettings`).
    private var unreadableSettings: String?

    /// Whether the user's settings were read, so changes to them can be saved and synced.
    public var canSaveSettings: Bool { unreadableSettings == nil }

    private var unsavedMessage: String {
        "\(unreadableSettings ?? "") Changes to notes, corrections and the ledger aren't saved until it can be read."
    }
    /// Told the character number of each change the user makes, for syncing to send it.
    public var onLocalChange: @MainActor (String) -> Void = { _ in /* Nothing syncs until syncing starts. */ }

    public init(repository: CharacterRepository, fetchAccount: @escaping @Sendable () async throws -> AccountSnapshot) {
        self.repository = repository
        self.fetchAccount = fetchAccount
    }

    /// Shows what was saved last time, without touching the network.
    public func load() {
        errorMessage = nil
        loadSnapshot()
        loadSettings()
        rebuild()
        locateChronicleFiles()
        loadRewardCatalog()
        loadCard()
    }

    private func loadSnapshot() {
        do {
            snapshot = try repository.loadSnapshot()
            lastRefresh = snapshot?.fetchedAt
            locateBoonFiles()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Reads the user's settings. When they can't be read, nothing is saved or synced until they can: saving the
    /// little that was read would overwrite the files, and syncing would spread the loss.
    private func loadSettings() {
        do {
            settings = try repository.loadSettings()
            unreadableSettings = nil
        } catch {
            unreadableSettings = error.localizedDescription
            errorMessage = unsavedMessage
        }
    }

    /// Reads the account again, then starts looking up the covers of any adventures that are new, without waiting
    /// for them: a first pass over a long history takes a while, and signing in shouldn't. The saved data stays as
    /// it was when reading fails.
    public func refresh() async {
        await readAccount()
        startCoverPass()
        nameUnreportedSheets()
    }

    private func readAccount() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        refreshProgress?.reset()
        let signOutsBefore = signOuts
        do {
            var fresh = try await fetchAccount()
            guard signOuts == signOutsBefore else { return }
            fresh.covers = snapshot?.covers ?? [:]
            try repository.saveSnapshot(fresh)
            snapshot = fresh
            lastRefresh = fresh.fetchedAt
            errorMessage = nil
            rebuild()
            // Only a roster just read from paizo.com says a session moved: another device's may be older (#55).
            followMovedSessions()
            locateChronicleFiles()
            findClaimableRewards()
        } catch { // Canceled: the user signed in anew meanwhile (R9.9).
            errorMessage = error is CancellationError ? nil : FailureMessage.text(for: error)
            return
        }
        await downloadCard()
        // A new user may have hundreds: they download after the refresh, which ends here (R1.7).
        startBoonDownloads()
        startRewardFetch()
    }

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

    /// Looks up the cover of each adventure in the sessions that has none yet and saves them with the account, so
    /// that showing one later asks nobody. A numbered adventure the catalog doesn't have is asked for again next time.
    /// One pass runs at a time; adventures that are new while it runs wait for the next refresh.
    private func startCoverPass() {
        guard let finder = coverFinder, coverPass == nil else { return }
        let adventures = Array(adventuresWithoutCover().prefix(Self.coversPerPass))
        guard !adventures.isEmpty else { return }
        coverPass = Task {
            keep(await finder.covers(of: adventures))
        }
    }

    /// Adds the covers a pass found to the account as it is now, which loading it again during the pass may have
    /// replaced, and saves them. A pass that signing out canceled keeps nothing.
    private func keep(_ found: [String: URL]) {
        guard !Task.isCancelled else { return }
        coverPass = nil
        guard !found.isEmpty, var current = snapshot else { return }
        current.covers.merge(found) { _, new in new }
        snapshot = current
        attempt { try repository.saveSnapshot(current) }
    }

    /// The adventures one pass asks for at most, so that a long history doesn't use up the requests the catalog
    /// allows an address in a few minutes; the rest follow on later refreshes.
    static let coversPerPass = 100

    private func adventuresWithoutCover() -> [AdventureEntry] {
        var known = Set(covers.keys)
        return (snapshot?.sessions ?? []).map(\.adventureEntry).filter { known.insert($0.id).inserted }
    }

    /// Forgets the site data (the user's settings stay).
    public func signOut() {
        signOuts += 1
        coverPass?.cancel()
        coverPass = nil
        namingPass?.cancel()
        namingPass = nil
        stopRewardFetch()
        stopBoonDownloads()
        do { try repository.deleteSnapshot() } catch { errorMessage = error.localizedDescription }
        snapshot = nil
        lastRefresh = nil
        boonFiles = [:]
        unavailableBoons = []
        chronicleFiles = [:]
        characterSheetFiles = [:]
        cardPDF = nil
        rebuild()
        findClaimableRewards()
    }

    public func settings(for number: String) -> CharacterSettings {
        settings[number] ?? CharacterSettings()
    }

    /// Changes one character's settings and saves them, when the change changed something.
    public func update(_ number: String, _ change: (inout CharacterSettings) -> Void) {
        updateAll { all in
            var changed = all[number] ?? CharacterSettings()
            change(&changed)
            if changed != (all[number] ?? CharacterSettings()) { all[number] = changed }
        }
    }

    /// Changes several characters' settings as one and saves once, so a stop between the steps of a move can't save
    /// half of it (#215): one character without what it gave, the other without what it took. Each character that
    /// changed is reported to syncing, after the save.
    func updateAll(_ change: (inout [String: CharacterSettings]) -> Void) {
        guard unreadableSettings == nil else {
            errorMessage = unsavedMessage
            return
        }
        var changed = settings
        change(&changed)
        let numbers = Set(changed.keys).union(settings.keys).filter { changed[$0] != settings[$0] }
        guard !numbers.isEmpty else { return }
        settings = changed
        saveSettings()
        numbers.sorted().forEach(onLocalChange)
    }

    /// Every character's settings, as syncing sends them.
    public var allSettings: [String: CharacterSettings] { settings }

    /// Takes settings merged from another device. Unlike `update`, the merged settings aren't reported as a local
    /// change; a sheet the look that follows files under its session is, as this device made that change.
    public func applyRemote(_ changes: [String: CharacterSettings]) {
        guard !changes.isEmpty, unreadableSettings == nil else { return }
        settings.merge(changes) { _, remote in remote }
        saveSettings()
        // Another device's unreported sessions and sheet readings can name sheets this one hasn't placed yet.
        locateChronicleFiles()
    }

    private func saveSettings() {
        do {
            try repository.saveSettings(settings)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        rebuild()
    }

    /// Runs work that may fail, showing its error the way a failed refresh shows; nil when it failed.
    public func attempt<Value>(_ work: () throws -> Value) -> Value? {
        do {
            return try work()
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// Shows a failure that happened away from any call to `attempt`.
    public func reportFailure(_ error: any Error) {
        errorMessage = error.localizedDescription
    }

    private func rebuild() {
        var roster = CharacterRoster(
            summaries: snapshot?.characters ?? [], sessions: snapshot?.sessions ?? [], settings: settings)
        roster.attach(snapshot?.boons ?? [])
        self.roster = roster
    }
}

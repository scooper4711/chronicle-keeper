import Foundation
import Observation
import OrganizedPlay
import TablesideAccounts
import TablesideShared

/// Which account the app shows: the user's own (signed in or not), or the fictional demo account.
@MainActor
@Observable
public final class AccountSession {
    public enum Mode: Equatable, Sendable {
        case signedOut
        case signedIn(email: String)
        case demo
    }

    public private(set) var mode: Mode
    public private(set) var store: CharacterStore
    /// True while paizo.com checks a sign-in.
    public private(set) var isSigningIn = false

    let live: LiveAccount
    /// The user's own account's store, kept for the whole run so syncing always has it, even during the demo.
    public let liveStore: CharacterStore
    /// Syncing of the user's data between their devices; nil when the build or iCloud doesn't allow it.
    public internal(set) var sync: SettingsSync?
    /// What the user must know about syncing, shown until they close it; nil when there is nothing to say.
    public var syncNotice: String?
    /// Why syncing couldn't start for a file that can't be read; nil otherwise (see `retrySync`).
    var syncRefusal: String?
    var isStartingSync = false
    /// Whether starting to sync has been tried, however it ended.
    var hasTriedSync = false
    /// Looks for chronicle sheets and boons again when iCloud Drive brings a change; nil without iCloud.
    private var chronicleWatcher: ICloudDocumentsWatcher?

    /// The parts that reach paizo.com and the user's files.
    public struct LiveAccount: Sendable {
        public let client: OrganizedPlayClient
        /// The one fence around the kept password: the client signs in through it too.
        public let password: KeptPassword
        public let repository: CharacterRepository
        /// What the client tells of each refresh's requests, for the progress bar; nil where nobody shows one.
        public let progress: RefreshProgress?

        /// `settings` remember that paizo.com refused the password; `retry` is how a step that stumbles is tried
        /// again (R9.8).
        @MainActor
        public init(
            store: any CredentialStore, settings: any SettingsStorage, http: HTTPClient,
            repository: CharacterRepository, retry: PaizoRetries = .standard
        ) {
            let progress = RefreshProgress()
            password = KeptPassword(
                store: store, refusals: SignInRefusals(storage: settings, key: "paizoRefusedSignIn"))
            client = OrganizedPlayClient(http: http, password: password, tally: progress, retry: retry)
            self.repository = repository
            self.progress = progress
        }
    }

    public init(live: LiveAccount) {
        self.live = live
        mode = live.password.email.map { .signedIn(email: $0) } ?? .signedOut
        let client = live.client
        liveStore = CharacterStore(repository: live.repository) { try await client.fetchAccount() }
        liveStore.useRewardSource(client)
        liveStore.useCardSource(client)
        liveStore.refreshProgress = live.progress
        store = liveStore
        store.load()
    }

    public var isDemo: Bool { mode == .demo }

    /// Starts keeping boon PDFs: in iCloud Drive when the build has it, otherwise beside the app's files.
    public func startBoons() async {
        guard liveStore.boonDownloads == nil else { return }
        let local = live.repository.folder ?? FileManager.default.temporaryDirectory
        let library = await BoonLibrary.standard(localFolder: local)
        await liveStore.useBoonDownloads(BoonDownloads(library: library, source: live.client))
    }

    /// Starts keeping chronicle PDFs: in iCloud Drive when the build has it, otherwise beside the app's files.
    public func startChronicles() async {
        guard liveStore.chronicleLibrary == nil else { return }
        let local = live.repository.folder ?? FileManager.default.temporaryDirectory
        let library = await ChronicleLibrary.standard(localFolder: local)
        liveStore.useChronicleLibrary(library)
        guard library.isInICloud else { return }
        // A boon PDF another device saved is seen too: it is in the same iCloud documents.
        let watcher = ICloudDocumentsWatcher { [liveStore] in
            liveStore.locateChronicleFiles()
            liveStore.locateBoonFiles()
        }
        watcher.start()
        chronicleWatcher = watcher
    }

    /// Looks for sheets added or removed while the app was in the background (#19).
    public func lookForChronicleFiles() {
        store.locateChronicleFiles()
    }

    /// Starts looking up the covers of the adventures in the user's sessions, in the catalog given.
    public func startCovers(search: any AdventureSearching) async {
        await liveStore.useCoverFinder(CoverFinder(search: search))
    }

    /// Reads the account because the user asked: after answers that got lost, the password may be sent once more.
    public func refreshAsAsked() async {
        await live.password.userAsked()
        await store.refresh()
    }

    public var canRefresh: Bool { mode != .signedOut && !store.isRefreshing }

    /// Signs out, or leaves the demo, from a menu: what goes wrong shows in the status bar.
    public func signOutOrSayWhy() async {
        do { try await signOut() } catch { store.errorMessage = error.localizedDescription }
    }

    /// `sessions` are added to the demo account's own, for a UI test that needs them.
    public func startDemo(adding sessions: [PlayedSession] = []) {
        let demo = CharacterStore(repository: InMemoryCharacterRepository(settings: DemoWealth.settings)) {
            DemoAccount.snapshot(fetchedAt: Date(), adding: sessions)
        }
        demo.useRewardSource(DemoRewards.Source())
        show(.demo, store: demo)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Demo Boons", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        let downloads = BoonDownloads(library: BoonLibrary(folder: folder), source: DemoBoons.Source())
        let chronicleFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent("Demo Chronicles", isDirectory: true)
        try? FileManager.default.removeItem(at: chronicleFolder)
        Task {
            await demo.refresh()
            await demo.useBoonDownloads(downloads)
            let chronicles = ChronicleLibrary(folder: chronicleFolder)
            demo.attempt { try DemoChronicles.addSheet(to: chronicles) }
            demo.useChronicleLibrary(chronicles)
        }
    }

    public func leaveDemo() {
        guard isDemo else { return }
        show(live.password.email.map { .signedIn(email: $0) } ?? .signedOut, store: liveStore)
    }

    private func show(_ newMode: Mode, store newStore: CharacterStore) {
        mode = newMode
        store = newStore
        store.load()
    }
}

// MARK: - The account in the shared account settings

extension AccountSession: AccountProvider {
    /// paizo.com's Organized Play pages, which sign in apart from Paizo's store.
    public var serviceName: String { "Paizo Organized Play" }

    public var state: AccountState {
        switch mode {
        case .signedOut: .signedOut
        case .signedIn(let email): .signedIn(email: email)
        case .demo: .signedIn(email: "the demo account")
        }
    }

    public var suggestedEmail: String {
        if case .signedIn(let email) = mode { return email }
        return ""
    }

    /// Where the password goes; while paizo.com checks it, what the check waits on (#158).
    public var footnote: String? {
        if isSigningIn, let note = liveStore.refreshProgress?.note { return note }
        return "Your password stays in your Keychain and is only ever sent to paizo.com."
    }

    public var signOutMessage: String {
        isDemo
            ? "This leaves the demo account."
            : "Chronicle Keeper forgets your paizo.com password and the characters it read. "
                + "Your notes, corrections and ledgers stay."
    }

    /// Checks the credentials with paizo.com and keeps them when it accepts them, then shows the account; the
    /// window reads it. Throws the reason, as the status bar would say it, when paizo.com says no.
    public func signIn(_ account: Credentials) async throws {
        isSigningIn = true
        defer { isSigningIn = false }
        // The account whose characters the store holds: iCloud Keychain may have changed the kept one meanwhile.
        let shownEmail = if case .signedIn(let email) = mode { email } else { live.password.email }
        do {
            try await live.client.signIn(account)
        } catch let error as CancellationError {
            throw error
        } catch {
            throw SignInFailure(message: FailureMessage.text(for: error))
        }
        if let shownEmail, shownEmail.caseInsensitiveCompare(account.email) != .orderedSame {
            // Another account: the first one's characters go.
            liveStore.signOut()
        }
        if store === liveStore {
            mode = .signedIn(email: account.email)
        } else {
            show(.signedIn(email: account.email), store: liveStore)
        }
    }

    /// Forgets the password and the site data; the user's own settings stay. In the demo, leaves it. Throws when
    /// the Keychain keeps the password, and the account stays signed in.
    public func signOut() async throws {
        guard !isDemo else {
            leaveDemo()
            return
        }
        try await live.password.forget()
        await live.client.signOut()
        liveStore.signOut()
        store = liveStore
        mode = .signedOut
    }
}

/// Why paizo.com didn't take a sign-in, in the words the app uses for it.
struct SignInFailure: LocalizedError, Equatable {
    let message: String

    var errorDescription: String? { message }
}

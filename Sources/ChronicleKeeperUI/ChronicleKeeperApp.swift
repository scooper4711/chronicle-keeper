import AppNotices
import CharacterPicks
import ChronicleKeeperAccount
import ChronicleKeeperDemo
import ChronicleKeeperKit
import LevelNotice
import PaintedSkins
import SwiftUI
import TablesideAccounts
import TablesideShared

/// The app, shared by the Mac and the iPad.
public struct ChronicleKeeperApp: App {
    @State private var session: AccountSession
    @State private var levelNotice: LevelNoticeKeeper

    public init() {
        let session = AccountSession(live: .standard())
        let arguments = ProcessInfo.processInfo.arguments
        // `-showsLevelNotice` brings up the notice about new levels in the demo, which never shows it otherwise.
        let showsLevelNotice = arguments.contains("-showsLevelNotice")
        _levelNotice = State(initialValue: showsLevelNotice ? .demo : .standard(for: session.liveStore))
        // `-demo` opens on the demo account, for UI tests and screenshots.
        if arguments.contains("-demo") { session.startDemo(adding: showsLevelNotice ? DemoLevelNotice.sessions : []) }
        // `-resetCharacterList` forgets the list's sort and filters, so one UI test's choices can't hide another's.
        if arguments.contains("-resetCharacterList") { CharacterListChoices.reset() }
        _session = State(initialValue: session)
    }

    private let portraits = PortraitStore.forApp()
    #if os(macOS)
    static let mainWindowID = "main"
    /// Takes a pick in the finder's window to a main window. Kept as state, so it is made once.
    @State private var picks = CharacterPicks()
    #endif

    public var body: some Scene {
        #if os(macOS)
        WindowGroup("Chronicle Keeper", id: Self.mainWindowID) {
            mainWindow
                .environment(\.characterPicks, picks)
                .frame(minWidth: 860, minHeight: 520)
        }
        .commands {
            AccountCommands(session: session)
            AboutCommands(info: .chronicleKeeper)
            SkinStyleCommands(AppSkins.style, isOffered: AppSkins.offersStyle)
            HelpCommands()
        }
        FinderWindow(session: session, portraits: portraits, picks: picks)
        Settings {
            TabView {
                AccountsSettingsTab { PaizoAccountSection() }
            }
            .environment(session)
            .frame(width: 460)
        }
        #else
        WindowGroup("Chronicle Keeper") { mainWindow }
            .commands {
                AccountCommands(session: session)
                AboutCommands(info: .chronicleKeeper)
            }
        AboutWindow(info: .chronicleKeeper)
        #endif
    }

    private var mainWindow: some View {
        MainWindow()
            .environment(session)
            .environment(levelNotice)
            .environment(\.portraits, portraits)
            .task { await session.startSync(portraits: portraits) }
            .task { await session.startBoons() }
            .task { await session.startChronicles() }
            .task { await session.startCovers(search: WarhornSearch.forApp) }
    }
}

extension AboutInfo {
    // Literal URLs that are known to parse.
    // swiftlint:disable force_unwrapping
    static let contactURL = URL(string: "https://github.com/scooper4711/chronicle-keeper/issues")!
    static let privacyPolicyURL = URL(string: "https://github.com/scooper4711/chronicle-keeper/blob/main/PRIVACY.md")!
    // swiftlint:enable force_unwrapping

    /// The About panel, with the licenses `make items` bundled for the item prices.
    static var chronicleKeeper: AboutInfo {
        guard let licenses = ItemPriceList.licensesFolder else { return chronicleKeeperNotices }
        return chronicleKeeperNotices.licensed(by: licenses)
    }

    private static let chronicleKeeperNotices = AboutInfo(
        appName: "Chronicle Keeper",
        tagline: "Keeps track of your Pathfinder Society and Starfinder Society characters: adventures, reputation, "
            + "XP and level, read from your My Organized Play page on paizo.com.",
        credits: [
            "Item names and prices come from the pf2e system for Foundry VTT and are used under the ORC License "
                + "and the Open Game License 1.0a, whose notices ship with the app.",
            "Item icons, the rosette beside Fame and the painted look's parchment, frames and panels are Rexard game "
                + "dev assets, used under license."
        ],
        contactURL: contactURL,
        privacyURL: privacyPolicyURL)
}

extension AccountSession.LiveAccount {
    /// The real paizo.com, the Keychain and the app's files.
    @MainActor
    static func standard() -> AccountSession.LiveAccount {
        let repository: CharacterRepository = (try? FileCharacterRepository.standard())
            ?? FileCharacterRepository(folder: FileManager.default.temporaryDirectory
                .appendingPathComponent("Chronicle Keeper", isDirectory: true))
        return AccountSession.LiveAccount(
            store: KeychainCredentialStore(), settings: UserDefaultsStorage.standard,
            // paizo.com gets a pause between one answer and the next request (R9.7).
            http: PacedHTTPClient(URLSessionHTTPClient()), repository: repository)
    }
}

extension LevelNoticeKeeper {
    /// Shows the notice once on this device. An account that couldn't be read at launch isn't a new one.
    static func standard(for store: CharacterStore) -> LevelNoticeKeeper {
        LevelNoticeKeeper(mark: .kept(), isNewInstall: store.lastRefresh == nil && store.errorMessage == nil)
    }

    /// Shows it at each launch, and leaves the device's own mark alone.
    static var demo: LevelNoticeKeeper {
        let forgetful = Mark { false } set: { /* Nothing to remember. */ }
        return LevelNoticeKeeper(mark: forgetful, isNewInstall: false, isForDemo: true)
    }
}

extension PortraitStore {
    static func forApp() -> PortraitStore {
        (try? standard()) ?? PortraitStore(
            folder: FileManager.default.temporaryDirectory.appendingPathComponent("Portraits", isDirectory: true))
    }
}

extension EnvironmentValues {
    @Entry var portraits = PortraitStore(
        folder: FileManager.default.temporaryDirectory.appendingPathComponent("Portraits", isDirectory: true))
}

/// The Account menu: refresh, the adventure finder, and signing out or leaving the demo.
struct AccountCommands: Commands {
    let session: AccountSession
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #else
    @FocusedValue(\.showsFinder) private var showsFinder
    #endif

    var body: some Commands {
        CommandMenu("Account") {
            Button("Refresh") { Task { await session.refreshAsAsked() } }
                .keyboardShortcut("r")
                .disabled(!session.canRefresh)
            Button("Who Can Play…", action: showFinder)
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(!canShowFinder)
            Divider()
            if session.isDemo {
                Button("Leave the Demo") { session.leaveDemo() }
            } else {
                Button("Sign Out") { Task { await session.signOutOrSayWhy() } }
                    .disabled(session.mode == .signedOut)
            }
        }
    }

    #if os(macOS)
    /// Its window needs no main window, so it opens whenever somebody is signed in.
    private var canShowFinder: Bool { session.mode != .signedOut }

    private func showFinder() { openWindow(id: FinderWindow.id) }
    #else
    private var canShowFinder: Bool { showsFinder != nil && session.mode != .signedOut }

    private func showFinder() { showsFinder?.wrappedValue = true }
    #endif
}

#if os(macOS)
/// The Help menu. The app has no help book, so the menu's own entry would only say that there is none.
struct HelpCommands: Commands {
    @Environment(\.openURL) private var openURL

    var body: some Commands {
        CommandGroup(replacing: .help) {
            Button("Chronicle Keeper Privacy Policy") { openURL(AboutInfo.privacyPolicyURL) }
        }
    }
}
#endif

#if os(iOS)
extension FocusedValues {
    @Entry var showsFinder: Binding<Bool>?
}
#endif

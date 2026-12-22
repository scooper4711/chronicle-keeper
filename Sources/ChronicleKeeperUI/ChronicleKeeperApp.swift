import AppNotices
import ChronicleKeeperKit
import PaintedSkins
import SwiftUI
import TablesideAccounts

/// The app, shared by the Mac and the iPad.
public struct ChronicleKeeperApp: App {
    @State private var session: AccountSession

    public init() {
        let session = AccountSession(live: .standard())
        // `-demo` opens on the demo account, for UI tests and screenshots.
        if ProcessInfo.processInfo.arguments.contains("-demo") { session.startDemo() }
        // `-resetCharacterList` forgets the list's sort and filters, so one UI test's choices can't hide another's.
        if ProcessInfo.processInfo.arguments.contains("-resetCharacterList") { CharacterListChoices.reset() }
        _session = State(initialValue: session)
    }

    private let portraits = PortraitStore.forApp()

    public var body: some Scene {
        WindowGroup("Chronicle Keeper") {
            MainWindow()
                .environment(session)
                .environment(\.portraits, portraits)
                .task { await session.startSync(portraits: portraits) }
                .task { await session.startBoons() }
                .task { await session.startChronicles() }
                .task { await session.startCovers(search: WarhornCatalog.forApp) }
            #if os(macOS)
                .frame(minWidth: 860, minHeight: 520)
            #endif
        }
        .commands {
            AccountCommands(session: session)
            AboutCommands(info: .chronicleKeeper)
            #if os(macOS)
            SkinStyleCommands(AppSkins.style, isOffered: AppSkins.offersStyle)
            #endif
        }
        #if os(iOS)
        AboutWindow(info: .chronicleKeeper)
        #else
        Settings {
            TabView {
                AccountsSettingsTab { PaizoAccountSection() }
            }
            .environment(session)
            .frame(width: 460)
        }
        #endif
    }
}

extension AboutInfo {
    // A literal URL that is known to parse.
    // swiftlint:disable:next force_unwrapping
    static let contactURL = URL(string: "https://github.com/scooper4711/chronicle-keeper/issues")!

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
                + "and the Open Game License 1.0a, whose notices ship with the app."
        ],
        contactURL: contactURL)
}

extension AccountSession.LiveAccount {
    /// The real paizo.com, the Keychain and the app's files.
    @MainActor
    static func standard() -> AccountSession.LiveAccount {
        let credentials = KeychainCredentialStore()
        let repository: CharacterRepository = (try? FileCharacterRepository.standard())
            ?? FileCharacterRepository(folder: FileManager.default.temporaryDirectory
                .appendingPathComponent("Chronicle Keeper", isDirectory: true))
        let progress = RefreshProgress()
        // paizo.com gets a pause between one answer and the next request (R9.7), and a step that stumbles is tried
        // again, at most 5 times, after 1 to 5 seconds (R9.8).
        let http = PacedHTTPClient(URLSessionHTTPClient())
        return AccountSession.LiveAccount(
            client: OrganizedPlayClient(http: http, credentials: credentials, tally: progress, retry: .paizo),
            credentials: credentials, repository: repository, progress: progress)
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
    @FocusedValue(\.showsFinder) private var showsFinder

    var body: some Commands {
        CommandMenu("Account") {
            Button("Refresh") { Task { await session.store.refresh() } }
                .keyboardShortcut("r")
                .disabled(!session.canRefresh)
            Button("Who Can Play…") { showsFinder?.wrappedValue = true }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(showsFinder == nil || session.mode == .signedOut)
            Divider()
            if session.isDemo {
                Button("Leave the Demo") { session.leaveDemo() }
            } else {
                Button("Sign Out") { Task { await session.signOutOrSayWhy() } }
                    .disabled(session.mode == .signedOut)
            }
        }
    }
}

extension FocusedValues {
    @Entry var showsFinder: Binding<Bool>?
}

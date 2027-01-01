import ChronicleKeeperAccount
import ChronicleKeeperKit
import ChronicleKeeperSkinUI
import PaintedSkins
import SwiftUI

/// The sign-in screen until there is an account to show, then campaigns and characters beside the selected one.
struct MainWindow: View {
    @Environment(AccountSession.self) private var session
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.portraits) private var portraits
    @State private var signsIn = false

    var body: some View {
        Group {
            if session.mode == .signedOut {
                SignInView { signsIn = true }
            } else {
                CharacterBrowser(store: session.store)
                    .id(ObjectIdentifier(session.store))
            }
        }
        // Here, not on the sign-in screen, which goes away once paizo.com takes the password. The form closes
        // itself after that; the sheet is never closed by the signed-in state, since a form that disappears
        // cancels its sign-in.
        .sheet(isPresented: $signsIn) { PaizoSignInForm() }
        // iCloud Drive may have brought or taken sheets while the app was away (#19).
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            session.lookForChronicleFiles()
            Task { await session.retrySync(portraits: portraits) }
        }
        .modifier(SyncNoticePresenter())
    }
}

/// The split view for one account's characters.
struct CharacterBrowser: View {
    let store: CharacterStore
    @Environment(AccountSession.self) private var session
    @State private var selection: CharacterRecord.ID?
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #else
    @State private var showsFinder = false
    #endif
    @State private var showsCard = false

    var body: some View {
        // A stack, not a safe area inset: a split view's columns don't all make room for an inset, which hid the
        // bottom of a character's page behind the bar.
        VStack(spacing: 0) {
            splitView
            StatusBar(store: store, isDemo: session.isDemo)
        }
        .background { BarGround().ignoresSafeArea() }
        #if os(macOS)
        .modifier(TakesCharacterPicks(selection: $selection))
        #else
        .sheet(isPresented: $showsFinder) {
            AdventureFinderView(store: store, search: session.adventureSearch) { selection = $0 }
                // As large as an iPad has room for; an iPhone's sheet fills the screen either way (#305).
                .presentationSizing(.page)
        }
        .focusedSceneValue(\.showsFinder, $showsFinder)
        #endif
        .sheet(isPresented: $showsCard) {
            if let card = store.cardPDF {
                OrganizedPlayCardSheet(pdf: card, title: store.cardTitle ?? "Organized Play")
            }
        }
        .modifier(LevelNoticePresenter(store: store))
        .skinned(for: selectedGame)
        // Again when the account changes: signing in as someone else forgets the first one's characters.
        .task(id: session.mode) { await refreshIfNeverRead() }
    }

    /// The selected character's game paints the window; with none selected it is Parchment.
    private var selectedGame: SkinGame {
        store.roster.characters.first { $0.id == selection }?.campaign.skinGame ?? .pathfinder
    }

    private var splitView: some View {
        NavigationSplitView {
            CharacterSidebar(roster: store.roster, claimable: store.claimableRewards, selection: $selection)
                .modifier(SidebarWidth())
            #if os(iOS)
                // On the iPhone only the sidebar's own toolbar shows while it is on screen.
                .toolbar { toolbar }
                .modifier(AccountMenuItem())
            #endif
        } detail: {
            detail
        }
        #if os(macOS)
        .toolbar { toolbar }
        #endif
    }

    @ViewBuilder private var detail: some View {
        if let record = store.roster.characters.first(where: { $0.id == selection }) {
            // A stack, so an adventure opens its session's details over the character; another character starts
            // again at its own overview.
            NavigationStack {
                CharacterDetailView(record: record, store: store)
            }
            .id(record.id)
            .skinned(for: record.campaign.skinGame)
        } else {
            EmptyPage(card: store.cardPDF, message: store.roster.characters.isEmpty
                ? "Refresh to read your characters from paizo.com." : "Pick a character in the sidebar.")
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button(action: showFinder) {
                // The app's own symbol (Resources/Symbols.xcassets): a chronicle sheet beside a magnifying glass
                // with a person in it.
                Label { Text("Who Can Play…") } icon: { Image("who.can.play", bundle: .module) }
            }
            .help("Find the characters who can still play an adventure")
            Button { showsCard = true } label: {
                Label("Show Your Organized Play ID", systemImage: "person.text.rectangle")
            }
            .help("Show your Organized Play ID card, as paizo.com hands it out")
            .disabled(store.cardPDF == nil)
            Button { Task { await session.refreshAsAsked() } } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .help("Read your characters and sessions from paizo.com again")
            .disabled(!session.canRefresh)
        }
    }

    private func showFinder() {
        #if os(macOS)
        openWindow(id: FinderWindow.id)
        #else
        showsFinder = true
        #endif
    }

    private func refreshIfNeverRead() async {
        guard store.lastRefresh == nil, session.canRefresh else { return }
        await store.refresh()
    }
}

/// The width of the list of characters. At the accessibility text sizes it is wide enough for a long word of a name,
/// such as "Bartholomew", which broke in the usual width (#246).
private struct SidebarWidth: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        let isLarge = typeSize.isAccessibilitySize
        content.navigationSplitViewColumnWidth(min: isLarge ? 320 : 240, ideal: isLarge ? 400 : 280)
    }
}

/// What the page says with no character selected, below the player's ID card once there is one. Painted it is on a
/// panel, in the panel's own inks: the system's grays are lost on a painted ground.
private struct EmptyPage: View {
    private static let title = "No Character Selected"
    private static let symbol = "person.crop.rectangle.stack"

    /// The player's ID card, shown in place of the symbol once a refresh has read it.
    let card: Data?
    let message: String
    @Environment(\.skin) private var skin

    var body: some View {
        if skin.id == .flat {
            ContentUnavailableView {
                if let card {
                    OrganizedPlayCardView(pdf: card).frame(maxWidth: 420).padding(.bottom, 12)
                    Text(Self.title)
                } else {
                    Label(Self.title, systemImage: Self.symbol)
                }
            } description: {
                Text(message)
            }
        } else {
            VStack(spacing: 10) {
                if let card {
                    OrganizedPlayCardView(pdf: card).frame(maxWidth: 420).padding(.bottom, 12)
                } else {
                    Image(systemName: Self.symbol).font(.largeTitle)
                }
                Text(Self.title).font(.title2.bold())
                Text(message).font(.callout).quiet()
            }
            .multilineTextAlignment(.center)
            .padding(32)
            .skinPanel { $0 }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .skinnedPage()
        }
    }
}

/// The bar's color below the status bar, where a phone's screen goes on.
private struct BarGround: View {
    @Environment(\.skin) private var skin

    var body: some View {
        skin.face(.bar)?.ground.color ?? .clear
    }
}

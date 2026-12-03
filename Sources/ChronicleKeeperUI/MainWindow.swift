import ChronicleKeeperKit
import PaintedSkins
import SwiftUI

/// The sign-in screen until there is an account to show, then campaigns and characters beside the selected one.
struct MainWindow: View {
    @Environment(AccountSession.self) private var session
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if session.mode == .signedOut {
                SignInView()
            } else {
                CharacterBrowser(store: session.store)
                    .id(ObjectIdentifier(session.store))
            }
        }
        // iCloud Drive may have brought or taken sheets while the app was away (#19).
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { session.lookForChronicleFiles() }
        }
    }
}

/// The split view for one account's characters.
struct CharacterBrowser: View {
    let store: CharacterStore
    @Environment(AccountSession.self) private var session
    @State private var selection: CharacterRecord.ID?
    @State private var showsFinder = false

    var body: some View {
        // A stack, not a safe area inset: a split view's columns don't all make room for an inset, which hid the
        // bottom of a character's page behind the bar.
        VStack(spacing: 0) {
            splitView
            StatusBar(store: store, isDemo: session.isDemo)
        }
        .background { BarGround().ignoresSafeArea() }
        .sheet(isPresented: $showsFinder) {
            AdventureFinderView(store: store, search: session.adventureSearch) { selection = $0 }
        }
        .skinned(for: selectedGame)
        .focusedSceneValue(\.showsFinder, $showsFinder)
        .task { await refreshIfNeverRead() }
    }

    /// The selected character's game paints the window; with none selected it is Parchment.
    private var selectedGame: SkinGame {
        store.roster.characters.first { $0.id == selection }?.campaign.skinGame ?? .pathfinder
    }

    private var splitView: some View {
        NavigationSplitView {
            CharacterSidebar(roster: store.roster, claimable: store.claimableRewards, selection: $selection)
                .navigationSplitViewColumnWidth(min: 240, ideal: 280)
            #if os(iOS)
                // On the iPhone only the sidebar's own toolbar shows while it is on screen.
                .toolbar { toolbar }
                .toolbar { ToolbarItem(placement: .topBarLeading) { AccountMenu() } }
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
            EmptyPage(message: store.roster.characters.isEmpty
                ? "Refresh to read your characters from paizo.com." : "Pick a character in the sidebar.")
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button { showsFinder = true } label: {
                // The app's own symbol (Resources/Symbols.xcassets): a chronicle sheet beside a magnifying glass
                // with a person in it.
                Label { Text("Who Can Play…") } icon: { Image("who.can.play", bundle: .module) }
            }
            .help("Find the characters who can still play an adventure")
            Button { Task { await store.refresh() } } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                .help("Read your characters and sessions from paizo.com again")
                .disabled(!session.canRefresh)
        }
    }

    private func refreshIfNeverRead() async {
        guard store.lastRefresh == nil, session.canRefresh else { return }
        await store.refresh()
    }
}

/// What the page says with no character selected. Painted it is on a panel, in the panel's own inks: the system's grays
/// are lost on a painted ground.
private struct EmptyPage: View {
    private static let title = "No Character Selected"
    private static let symbol = "person.crop.rectangle.stack"

    let message: String
    @Environment(\.skin) private var skin

    var body: some View {
        if skin.id == .flat {
            ContentUnavailableView(Self.title, systemImage: Self.symbol, description: Text(message))
        } else {
            VStack(spacing: 10) {
                Image(systemName: Self.symbol).font(.largeTitle)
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

/// The last refresh, a refresh in progress, or what went wrong.
struct StatusBar: View {
    let store: CharacterStore
    let isDemo: Bool
    @Environment(AccountSession.self) private var session

    var body: some View {
        HStack(spacing: 8) {
            if store.isRefreshing {
                ProgressView().controlSize(.small)
                Text("Reading paizo.com…")
            } else if let error = store.errorMessage {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                // Never cut short: a site-change message ends with where to find an update.
                Text(error)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            } else if let date = store.lastRefresh {
                Text("Read \(date, format: .relative(presentation: .named))")
            }
            Spacer()
            if isDemo {
                Text("Demo account").quiet()
                Button("Leave the Demo") { session.leaveDemo() }
            }
        }
        .font(.caption)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .skinBar { $0.background(.bar) }
    }
}

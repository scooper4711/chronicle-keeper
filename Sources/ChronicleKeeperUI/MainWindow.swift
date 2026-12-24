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
        .alert("Syncing Started Over", isPresented: showsSyncNotice, presenting: session.syncNotice) { _ in
            Button("OK") { session.syncNotice = nil }
        } message: { Text($0) }
    }

    private var showsSyncNotice: Binding<Bool> {
        Binding { session.syncNotice != nil } set: { if !$0 { session.syncNotice = nil } }
    }
}

/// The split view for one account's characters.
struct CharacterBrowser: View {
    let store: CharacterStore
    @Environment(AccountSession.self) private var session
    @State private var selection: CharacterRecord.ID?
    @State private var showsFinder = false
    @State private var showsCard = false
    /// The session the notice about new levels opened, until another character is chosen.
    @State private var opened: OpenedSession?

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
        .sheet(isPresented: $showsCard) {
            if let card = store.cardPDF {
                OrganizedPlayCardSheet(pdf: card, title: store.cardTitle ?? "Organized Play")
            }
        }
        .modifier(LevelNoticePresenter(store: store) { opened = $0; selection = $0.characterID })
        .onChange(of: selection) { _, number in if opened?.characterID != number { opened = nil } }
        .skinned(for: selectedGame)
        .focusedSceneValue(\.showsFinder, $showsFinder)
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
            let opened = opened?.characterID == record.id ? opened : nil
            CharacterPage(record: record, store: store, opened: opened)
                .id(PageID(characterID: record.id, opened: opened))
                .skinned(for: record.campaign.skinGame)
        } else {
            EmptyPage(card: store.cardPDF, message: store.roster.characters.isEmpty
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

/// The last refresh, a refresh in progress, or what went wrong.
///
/// Like the system's own bars, its text stops growing at the largest standard size, and a long press shows it larger
/// (the large content viewer). On a narrow screen it drops the "Demo account" label, then takes two lines, rather than
/// wrapping each item letter by letter (#85).
struct StatusBar: View {
    let store: CharacterStore
    let isDemo: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                StatusText(store: store)
                Spacer(minLength: 8)
                DemoControls(isDemo: isDemo, showsLabel: true)
            }
            HStack(spacing: 8) {
                StatusText(store: store)
                Spacer(minLength: 8)
                DemoControls(isDemo: isDemo, showsLabel: false)
            }
            VStack(alignment: .leading, spacing: 4) {
                StatusText(store: store)
                DemoControls(isDemo: isDemo, showsLabel: false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.caption)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .skinBar { $0.background(.bar) }
    }
}

/// The bar's account of reading paizo.com.
private struct StatusText: View {
    let store: CharacterStore

    var body: some View {
        HStack(spacing: 8) {
            if store.isRefreshing {
                RefreshProgressView(progress: store.refreshProgress)
                // What the calls wait on, when they do, so a slow paizo.com doesn't look like a hung app.
                Text(store.refreshProgress?.note ?? "Reading paizo.com…").lineLimit(1)
            } else if let error = store.errorMessage {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                // Never cut short: a site-change message ends with where to find an update.
                Text(error)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            } else if let count = store.boonDownload {
                ProgressView(value: Double(count.done), total: Double(max(count.total, 1)))
                    .frame(width: 120)
                    .accessibilityLabel("Downloading boons")
                Text(store.refreshProgress?.note ?? "Downloading boons: \(count.done) of \(count.total)").lineLimit(1)
            } else if let date = store.lastRefresh {
                Text("Read \(date, format: .relative(presentation: .named))").lineLimit(1)
            }
        }
        .accessibilityShowsLargeContentViewer()
    }
}

/// Leaving the demo, with a label that says it is the demo where there is room for one.
private struct DemoControls: View {
    let isDemo: Bool
    let showsLabel: Bool
    @Environment(AccountSession.self) private var session

    var body: some View {
        if isDemo {
            HStack(spacing: 8) {
                if showsLabel { Text("Demo account").quiet().lineLimit(1) }
                Button("Leave the Demo") { session.leaveDemo() }
                    .lineLimit(1)
                    .accessibilityShowsLargeContentViewer()
            }
        }
    }
}

/// A refresh's progress (R1.18): a bar that fills as paizo.com's answers come back, or a spinner before the first
/// request is known and for an account that reads nothing.
private struct RefreshProgressView: View {
    let progress: RefreshProgress?

    var body: some View {
        if let progress, progress.expected > 0 {
            ProgressView(value: progress.fraction)
                .frame(width: 120)
                .accessibilityLabel("Reading paizo.com")
                .accessibilityValue("\(progress.answered) of \(progress.expected) requests")
        } else {
            ProgressView().controlSize(.small)
        }
    }
}

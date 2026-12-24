import ChronicleKeeperKit
import LevelNotice
import SwiftUI

/// Tells the player once which sessions count differently since the app knows more adventures' levels (#202). Each
/// one opens its page here, where the choices are, and going back returns to the list until the player is done.
struct LevelNoticeSheet: View {
    let store: CharacterStore
    /// This sheet's own copy, so that closing the notice in another window leaves this one whole.
    @State private var notice: LevelNotice
    @State private var path: [NoticedSession] = []
    @Environment(\.dismiss) private var dismiss

    init(notice: LevelNotice, store: CharacterStore) {
        self.store = store
        _notice = State(initialValue: notice)
    }

    var body: some View {
        NavigationStack(path: $path) {
            list
                .navigationTitle(notice.title)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
                .navigationDestination(for: NoticedSession.self, destination: page)
        }
        // What the player chose on a session's page shows in the list.
        .onChange(of: path) { _, path in if path.isEmpty { notice = LevelNotice(for: store) } }
        #if os(macOS)
        .frame(minWidth: 640, minHeight: 560)
        #endif
    }

    private var list: some View {
        List {
            Section { Text(notice.introduction) }
            ForEach(notice.characters) { character in
                Section {
                    ForEach(character.sessions) { row($0, of: character) }
                } header: {
                    header(character)
                }
            }
            if !notice.advice.isEmpty {
                Section { ForEach(notice.advice, id: \.self) { Text($0).font(.callout) } }
            }
        }
        .accessibilityIdentifier("level-notice")
    }

    private func page(_ session: NoticedSession) -> some View {
        let game = store.roster.characters.first { $0.id == session.characterID }?.campaign.skinGame
        return SessionDetailView(characterID: session.characterID, route: session.route, store: store)
            .skinned(for: game ?? .pathfinder)
            #if os(macOS)
            // A Mac's sheet has no title bar for the system's own way back.
            .navigationBarBackButtonHidden()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Back") { path = [] } } }
            #endif
    }

    private func header(_ character: CharacterChange) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(character.name).font(.headline)
            if let total = character.total { Text(total).font(.subheadline) }
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
    }

    private func row(_ session: SessionChange, of character: CharacterChange) -> some View {
        Button {
            path = [NoticedSession(characterID: character.id, route: SessionRoute(sessionID: session.id))]
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.title)
                    Text(session.explanation).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// A session opened from the list, with the character it belongs to.
private struct NoticedSession: Hashable {
    let characterID: CharacterRecord.ID
    let route: SessionRoute
}

/// Brings the notice up when it is due: once the account and the player's own data are there, and no other sheet or
/// alert is.
struct LevelNoticePresenter: ViewModifier {
    /// How long to wait for the other devices' changes; a device that never syncs still gets the notice.
    private static let longestWait = 30

    let store: CharacterStore
    @Environment(AccountSession.self) private var session
    @Environment(LevelNoticeKeeper.self) private var keeper
    /// The notice this window shows.
    @State private var notice: LevelNotice?
    @State private var isShown = false

    func body(content: Content) -> some View {
        content
            .task(id: store.lastRefresh) { await showWhenDue() }
            .sheet(isPresented: $isShown) {
                if let notice {
                    LevelNoticeSheet(notice: notice, store: store).onAppear(perform: keeper.appeared)
                }
            }
    }

    private func showWhenDue() async {
        guard keeper.isDue, session.isDemo == keeper.isForDemo, store.lastRefresh != nil else { return }
        do {
            if !session.isDemo { try await waitForSync() }
            guard keeper.notice(for: store) != nil else { return }
            while OpenSheets.isAnyOpen { try await Task.sleep(for: .seconds(1)) }
            // Again: meanwhile another window may have shown it, or the player changed something.
            notice = keeper.notice(for: store)
            isShown = notice != nil
        } catch {
            // Canceled: the account was read again or left, and the task for that looks anew.
        }
    }

    /// A choice made on another device counts, so its changes come first where there are any.
    private func waitForSync() async throws {
        for _ in 0..<Self.longestWait {
            if await session.hasOtherDevicesChanges() { return }
            try await Task.sleep(for: .seconds(1))
        }
    }
}

/// Whether a sheet, an alert or a popover is up, whichever view opened it.
@MainActor
private enum OpenSheets {
    static var isAnyOpen: Bool {
        #if os(macOS)
        NSApplication.shared.windows.contains { $0.attachedSheet != nil }
        #else
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
        #endif
    }
}

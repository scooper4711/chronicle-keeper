import ChronicleKeeperKit
import LevelNotice
import SwiftUI

/// Tells the player once which sessions count differently since the app knows more adventures' levels (#202). Each
/// one opens its page, where the choices are.
struct LevelNoticeSheet: View {
    let notice: LevelNotice
    let open: (OpenedSession) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section { Text(notice.introduction) }
                ForEach(notice.characters) { character in
                    Section {
                        ForEach(character.sessions) { row($0, of: character) }
                    } header: {
                        header(character)
                    }
                }
                Section {
                    ForEach(notice.advice, id: \.self) { Text($0).font(.callout) }
                }
            }
            .accessibilityIdentifier("level-notice")
            .navigationTitle(notice.title)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 440)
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
            open(OpenedSession(characterID: character.id, route: SessionRoute(sessionID: session.id)))
            dismiss()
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

/// A session to open on its character's page from elsewhere in the app.
struct OpenedSession: Hashable {
    let characterID: CharacterRecord.ID
    let route: SessionRoute
}

/// Brings the notice up when it is due: once the account and the player's own data are there, and no other sheet or
/// alert is.
struct LevelNoticePresenter: ViewModifier {
    /// How long to wait for the other devices' changes; a device that never syncs still gets the notice.
    private static let longestWait = 30

    let store: CharacterStore
    let open: (OpenedSession) -> Void
    @Environment(AccountSession.self) private var session
    @Environment(LevelNoticeKeeper.self) private var keeper
    @State private var isShown = false

    func body(content: Content) -> some View {
        content
            .task(id: store.lastRefresh) { await showWhenDue() }
            .sheet(isPresented: $isShown, onDismiss: keeper.close) {
                if let notice = keeper.notice {
                    LevelNoticeSheet(notice: notice, open: open).onAppear(perform: keeper.appeared)
                }
            }
    }

    private func showWhenDue() async {
        guard keeper.isDue, session.isDemo == keeper.isForDemo, store.lastRefresh != nil else { return }
        do {
            if !session.isDemo { try await waitForSync() }
            keeper.look(at: store)
            guard keeper.notice != nil else { return }
            while OpenSheets.isAnyOpen { try await Task.sleep(for: .seconds(1)) }
            isShown = true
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

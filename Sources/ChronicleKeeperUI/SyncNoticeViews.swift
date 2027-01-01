import ChronicleKeeperAccount
import ChronicleKeeperKit
import SwiftUI

/// What the app says while syncing is paused, in the words the kit has for the other apps' libraries
/// (`SyncSettingsText`).
enum SyncPauseText {
    static let reason = "Syncing is paused, because Chronicle Keeper's iCloud data was deleted."
    static let resume = "Turn Syncing Back On"

    #if os(macOS)
    static let place = "in Chronicle Keeper's settings, under Accounts"
    #else
    static let place = "under Accounts in the Account menu"
    #endif
}

extension SyncNotice {
    var title: String {
        switch self {
        case .startedOver: "Syncing Started Over"
        case .paused: "Syncing Is Paused"
        }
    }

    var message: String {
        switch self {
        case .startedOver:
            "Chronicle Keeper couldn't read what it last synced with iCloud, so it compares this device with iCloud "
                + "again. Where they differ, this device's notes, corrections and gold are kept. Check any changes you "
                + "made lately on another device."
        case .paused:
            "\(SyncPauseText.reason) Everything on this device is still here. To put it back in iCloud, choose "
                + "“\(SyncPauseText.resume)” \(SyncPauseText.place)."
        }
    }
}

/// The account settings' section for iCloud, there only while syncing waits for the user.
struct SyncPauseSection: View {
    @Environment(AccountSession.self) private var session

    var body: some View {
        if session.isSyncPaused {
            Section("iCloud") {
                Text(SyncPauseText.reason).fixedSize(horizontal: false, vertical: true)
                Button(SyncPauseText.resume) { Task { await session.resumeSync() } }
            }
        }
    }
}

/// Says what the user must know about syncing, once no sheet is open: the alert would close it, with what the user is
/// typing there.
struct SyncNoticePresenter: ViewModifier {
    @Environment(AccountSession.self) private var session
    @State private var shown: SyncNotice?

    func body(content: Content) -> some View {
        content
            .task(id: session.syncNotice) { await showWhenFree() }
            .alert(shown?.title ?? "", isPresented: isShown, presenting: shown) { _ in
                Button("OK") { Task { await session.closeSyncNotice() } }
            } message: { Text($0.message) }
    }

    private var isShown: Binding<Bool> {
        Binding { shown != nil } set: { if !$0 { shown = nil } }
    }

    private func showWhenFree() async {
        while session.syncNotice != nil, OpenSheets.isAnyOpen {
            guard (try? await Task.sleep(for: .seconds(1))) != nil else { return }
        }
        shown = session.syncNotice
    }
}

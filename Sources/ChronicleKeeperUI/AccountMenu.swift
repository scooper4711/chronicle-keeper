#if os(iOS)
import AppNotices
import ChronicleKeeperKit
import PaintedSkins
import SwiftUI
import TablesideAccounts

/// The iPhone and iPad stand-in for the Mac's Account, Settings and Help menus: About, the account settings, and
/// signing out or leaving the demo.
struct AccountMenu: View {
    @Environment(AccountSession.self) private var session
    @State private var showsAbout = false
    @State private var showsAccounts = false

    var body: some View {
        Menu {
            Button { showsAbout = true } label: { Label("About Chronicle Keeper", systemImage: "info.circle") }
            SkinStylePicker(AppSkins.style, isOffered: AppSkins.offersStyle)
            Button { showsAccounts = true } label: { Label("Accounts…", systemImage: "person.crop.circle") }
            Divider()
            if session.isDemo {
                Button { session.leaveDemo() } label: {
                    Label("Leave the Demo", systemImage: "rectangle.portrait.and.arrow.right")
                }
            } else {
                Button(role: .destructive) { Task { await session.signOutOrSayWhy() } } label: {
                    Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                }
            }
        } label: {
            Label("Account", systemImage: "person.crop.circle")
        }
        // The menu sits in a painted face, whose light accent would otherwise tint these system sheets and leave
        // Done and Update Password… white on white. Only the tint: systemLook() also flattens the sheets' gray text
        // and Sign Out's red to the primary color.
        .sheet(isPresented: $showsAbout) { AboutSheet(info: .chronicleKeeper).tint(nil) }
        .sheet(isPresented: $showsAccounts) {
            AccountsSheet { PaizoAccountSection() }
                .environment(session)
                .tint(nil)
        }
    }
}
#endif

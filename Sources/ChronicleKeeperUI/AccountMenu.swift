#if os(iOS)
import AppNotices
import ChronicleKeeperAccount
import ChronicleKeeperKit
import PaintedSkins
import SwiftUI
import TablesideAccounts

/// The Account menu in the bar, with the sheets it opens. They are attached to the page, not to the menu: from there
/// the painted bar's light text reached them, and the licenses in About were white on white.
struct AccountMenuItem: ViewModifier {
    @Environment(AccountSession.self) private var session
    @State private var shown: AccountSheet?

    func body(content: Content) -> some View {
        content
            .toolbar { ToolbarItem(placement: .topBarLeading) { AccountMenu(shown: $shown) } }
            .sheet(item: $shown) { sheet in
                switch sheet {
                case .about: AboutSheet(info: .chronicleKeeper)
                case .accounts: AccountsSheet { PaizoAccountSection() }.environment(session)
                }
            }
    }
}

/// What the Account menu opens.
private enum AccountSheet: Identifiable {
    case about, accounts

    var id: Self { self }
}

/// The iPhone and iPad stand-in for the Mac's Account, Settings and Help menus: About, the account settings, and
/// signing out or leaving the demo.
private struct AccountMenu: View {
    @Binding var shown: AccountSheet?
    @Environment(AccountSession.self) private var session

    var body: some View {
        Menu {
            Button { shown = .about } label: { Label("About Chronicle Keeper", systemImage: "info.circle") }
            SkinStylePicker(AppSkins.style, isOffered: AppSkins.offersStyle)
            Button { shown = .accounts } label: { Label("Accounts…", systemImage: "person.crop.circle") }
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
    }
}
#endif

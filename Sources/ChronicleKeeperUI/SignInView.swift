import ChronicleKeeperAccount
import ChronicleKeeperDemo
import ChronicleKeeperKit
import SwiftUI
import TablesideAccounts

/// The window while nobody is signed in: what the app reads, signing in to paizo.com, or the demo account.
struct SignInView: View {
    @Environment(AccountSession.self) private var session
    /// Opens the sign-in form, which the window presents so it outlives this screen.
    let signIn: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            header
            buttons
            if let footnote = session.footnote {
                Text(footnote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 380)
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var header: some View {
        VStack(spacing: 8) {
            Image(systemName: "person.text.rectangle")
                .font(.system(size: 48))
                .foregroundStyle(.tint)
            Text("Chronicle Keeper").font(.largeTitle.bold())
            Text("Sign in with your paizo.com account to read your characters from My Organized Play.")
                .foregroundStyle(.secondary)
        }
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            Button("Sign In…", action: signIn)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            Button("Try the Demo Account") { session.startDemo() }
                .buttonStyle(.borderless)
                .foregroundStyle(.tint)
        }
    }
}

/// The kit's sign-in form for paizo.com. A view of its own, so the form's footnote follows what the sign-in waits
/// on while paizo.com is slow or a call is tried again (#158).
struct PaizoSignInForm: View {
    @Environment(AccountSession.self) private var session

    var body: some View {
        AccountSignInForm(provider: session)
    }
}

/// The account settings' section for paizo.com, on the Mac's Settings window and the iPad's Accounts sheet, and one
/// for iCloud while syncing is paused.
struct PaizoAccountSection: View {
    @Environment(AccountSession.self) private var session

    var body: some View {
        AccountSection(provider: session)
        SyncPauseSection()
    }
}

#if os(macOS)
import AppKit
import CharacterPicks
import ChronicleKeeperAccount
import ChronicleKeeperKit
import SwiftUI

/// "Who can play…?" in a window of its own, which the player can move, resize and keep open beside a character
/// (R3.12). Opened from the toolbar or the Account menu, never by the system at launch.
struct FinderWindow: Scene {
    static let id = "who-can-play"
    let session: AccountSession
    let portraits: PortraitStore
    let picks: CharacterPicks

    var body: some Scene {
        Window("Who Can Play…?", id: Self.id) {
            FinderWindowContent(picks: picks)
                .environment(session)
                .environment(\.portraits, portraits)
                .skinned(for: .pathfinder)
                .frame(minWidth: 480, minHeight: 420)
        }
        .defaultSize(width: 720, height: 760)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        // The Account menu has the command, which is off while nobody is signed in.
        .commandsRemoved()
    }
}

/// The finder for the account on screen, or what to do first when there is none.
private struct FinderWindowContent: View {
    let picks: CharacterPicks
    @Environment(AccountSession.self) private var session
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if session.mode == .signedOut {
            ContentUnavailableView(
                "Not Signed In", systemImage: "person.crop.circle.badge.questionmark",
                description: Text("Sign in to paizo.com in the main window to see who can play an adventure."))
        } else {
            AdventureFinderView(store: session.store, search: session.adventureSearch) { character in
                picks.pick(character) { openWindow(id: ChronicleKeeperApp.mainWindowID) }
            }
            // Another account's adventures and characters are another question.
            .id(ObjectIdentifier(session.store))
        }
    }
}

/// Makes a main window the one that picks go to: when it opens and whenever the player comes back to it. A pick
/// brings it forward, so that the character never changes where nobody can see it.
struct TakesCharacterPicks: ViewModifier {
    @Binding var selection: CharacterRecord.ID?
    @Environment(\.characterPicks) private var picks
    @State private var id = UUID()
    @State private var window: NSWindow?

    func body(content: Content) -> some View {
        content
            .background { WindowReader(window: $window) }
            // A window that closed must not get picks, whether or not its views are told that they disappear.
            .onChange(of: window) { if window == nil { picks?.close(id) } else { use() } }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
                if let window, note.object as? NSWindow === window { use() }
            }
            .onDisappear { picks?.close(id) }
    }

    private func use() {
        guard let window, let picks else { return }
        picks.use(id) { [weak window, selection = $selection] character in
            selection.wrappedValue = character
            window?.deminiaturize(nil)
            window?.makeKeyAndOrderFront(nil)
        }
    }
}

/// Finds the window a view is in.
private struct WindowReader: NSViewRepresentable {
    @Binding var window: NSWindow?

    func makeNSView(context _: Context) -> ReaderView {
        ReaderView { window = $0 }
    }

    func updateNSView(_ view: ReaderView, context: Context) { /* The window doesn't change with the state. */ }

    final class ReaderView: NSView {
        private let found: (NSWindow?) -> Void

        init(found: @escaping (NSWindow?) -> Void) {
            self.found = found
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder _: NSCoder) { fatalError("made in code only") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // After the update that is under way, which a change of state must not interrupt.
            Task { [weak self] in
                guard let self else { return }
                self.found(self.window)
            }
        }
    }
}

extension EnvironmentValues {
    /// Where a main window signs up for picks: the one object that the app's finder window uses too.
    @Entry var characterPicks: CharacterPicks?
}
#endif

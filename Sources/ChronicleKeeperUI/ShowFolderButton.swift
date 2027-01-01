import ChronicleKeeperAccount
import ChronicleKeeperKit
import SwiftUI
#if os(macOS)
import AppKit
#endif

/// "Show in Finder" on the Mac, "Show in Files" on iPad and iPhone, beside a section's title: opens the folder of the
/// character's chronicle sheets or boons (R3.11). It isn't there before the folder exists, nor on iPad and iPhone for
/// a folder on the device only, which the Files app doesn't show.
struct ShowFolderButton: View {
    let library: (any ICloudDocumentLibrary)?
    let characterFolder: URL?
    /// Whether its section is too narrow for the button's words, whatever the device.
    var isNarrow = false
    @Environment(\.openURL) private var openURL
    @State private var isRefused = false
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    var body: some View {
        if let folder {
            Button { show(folder) } label: {
                if isCompact {
                    Label(Self.title, systemImage: "folder").labelStyle(.iconOnly)
                } else {
                    Label(Self.title, systemImage: "folder")
                }
            }
            .buttonStyle(.bordered).fixedSize()
            .help(Self.help)
            .alert("The Files App Didn't Open the Folder", isPresented: $isRefused) {
                Button("OK") { /* The alert closes by itself. */ }
            } message: {
                Text("Open the Files app, then Chronicle Keeper in iCloud Drive.")
            }
        }
    }

    /// On an iPhone, and in a narrow section, the title row has room for the icon only.
    private var isCompact: Bool {
        #if os(iOS)
        isNarrow || sizeClass == .compact
        #else
        isNarrow
        #endif
    }

    private var folder: URL? {
        guard let library, let characterFolder else { return nil }
        #if os(iOS)
        guard library.isInICloud else { return nil }
        #endif
        return library.folderToShow(characterFolder)
    }

    #if os(macOS)
    static let title = "Show in Finder"
    static let help = "Open this character's folder in the Finder"

    private func show(_ folder: URL) {
        NSWorkspace.shared.open(folder)
    }
    #else
    static let title = "Show in Files"
    static let help = "Open this character's folder in the Files app"

    /// The Files app opens a folder of the app's iCloud Drive at a `shareddocuments:` link shaped like a file URL,
    /// with an empty host: `shareddocuments:///private/var/…`.
    private func show(_ folder: URL) {
        var link = URLComponents()
        link.scheme = "shareddocuments"
        link.host = ""
        link.path = folder.path
        guard let url = link.url else { return isRefused = true }
        openURL(url) { isOpened in isRefused = !isOpened }
    }
    #endif
}

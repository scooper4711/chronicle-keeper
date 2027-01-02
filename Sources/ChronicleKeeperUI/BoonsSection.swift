import ChronicleKeeperAccount
import ChronicleKeeperKit
import ChronicleKeeperSkinUI
import PDFKit
import PaintedSkins
import QuickLook
import SwiftUI

/// The character's boons from the Boons tab, each with its PDF to open, share or print, under the free rewards that
/// are waiting to be claimed (R3.9). The sparkle on the title's line shows those while the section is folded.
struct BoonsSection: View {
    let boons: [Boon]
    let claimable: [ClaimableReward]
    let store: CharacterStore
    @State private var preview: URL?

    var body: some View {
        CollapsibleSection("Boons (\(boons.count))", id: "boons") {
            ClaimSparkle(rewards: claimable)
            let library = store.boonDownloads?.library
            // The boons hold the Boons tab's name for the character; with none, the library's own folder.
            let folder = boons.first.map { library?.characterFolder(name: $0.characterName) } ?? library?.folder
            ShowFolderButton(library: library, characterFolder: folder)
        } content: {
            if !claimable.isEmpty {
                Text("Ready to Claim (\(claimable.count))").font(.subheadline.bold())
                ClaimableRewardsList(rewards: claimable)
            }
            if boons.isEmpty {
                Text("No boons on paizo.com for this character.").quiet()
            }
            let links = store.accessLinks
            ForEach(boons) { boon in
                Divider()
                BoonRow(boon: boon, file: store.boonFiles[boon.id], library: store.boonDownloads?.library,
                        state: state(of: boon), uses: links.uses(of: AccessLink(boon: boon))) { preview = $0 }
            }
            if let library = store.boonDownloads?.library, !boons.isEmpty {
                Text(library.isInICloud
                     ? "The PDFs are in iCloud Drive, in Chronicle Keeper › Boons, on all your devices."
                     : "The PDFs are kept on this device only.")
                    .font(.caption).quiet()
            }
        }
        .quickLookPreview($preview)
    }

    private func state(of boon: Boon) -> BoonRow.State {
        if store.boonFiles[boon.id] != nil { return .saved }
        if store.unavailableBoons.contains(boon.id) { return .unavailable }
        return store.isDownloadingBoons ? .downloading : .notDownloaded
    }
}

/// One boon: its name, what it does and how many uses are left, the purchase it is linked to (R5.10), and its PDF's
/// buttons.
struct BoonRow: View {
    enum State { case saved, downloading, notDownloaded, unavailable }

    let boon: Boon
    let file: URL?
    let library: BoonLibrary?
    let state: State
    /// The purchases the user linked to it, of any character.
    let uses: [AccessLinkUse]
    let open: (URL) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(boon.name)
                Text(boon.summary).font(.caption).quiet().lineLimit(3)
                if let uses = usesText {
                    Text(uses).font(.caption).quiet()
                }
                if !uses.isEmpty {
                    Label("Used for \(uses.summary)", systemImage: "checkmark.circle.fill")
                        .font(.caption).quiet()
                }
            }
            Spacer(minLength: 8)
            actions
        }
        .font(.callout)
    }

    private var usesText: String? {
        // Not `quantity`: paizo.com counts the whole account there, so it isn't this character's (#178).
        guard boon.isConsumable else { return nil }
        return boon.remainingUses.map { "Consumable · \($0) left" } ?? "Consumable"
    }

    @ViewBuilder private var actions: some View {
        switch state {
        case .saved:
            if let file { BoonFileButtons(file: file, library: library, open: open) }
        case .downloading:
            ProgressView().controlSize(.small)
        case .notDownloaded:
            Text("Not downloaded").font(.caption).quiet()
        case .unavailable:
            Text("Not available yet").font(.caption).quiet()
                .help("paizo.com didn't hand over this boon's PDF; some boons need an adventure played first")
        }
    }
}

/// Open, Share and Print for a saved boon PDF. A PDF saved on another device is brought down from iCloud first,
/// with a spinner in place of the buttons meanwhile.
struct BoonFileButtons: View {
    let file: URL
    let library: BoonLibrary?
    let open: (URL) -> Void
    @State private var isDownloading = false
    @State private var hasNotArrived = false

    var body: some View {
        HStack(spacing: 4) {
            if isDownloading {
                ProgressView().controlSize(.small).help("Downloading the boon's PDF from iCloud")
            } else {
                if hasNotArrived {
                    Image(systemName: "icloud.slash").quiet()
                        .help("The PDF hasn't arrived from iCloud yet. Check that this device is online and signed "
                            + "in to iCloud, then try again.")
                }
                Button { whenOnDevice { open(file) } } label: {
                    Label("Open", systemImage: "doc.text.magnifyingglass")
                }
                .help("Open the boon's PDF")
                ShareLink(item: file) { Label("Share", systemImage: "square.and.arrow.up") }
                    .help("Send the boon's PDF, for example to your GM")
                Button { whenOnDevice { BoonPrinter.print(file) } } label: { Label("Print", systemImage: "printer") }
                    .help("Print the boon")
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }

    /// Runs the action once the PDF is on this device; tells the user when iCloud doesn't bring it in time.
    private func whenOnDevice(_ action: @escaping @MainActor () -> Void) {
        guard let library, !library.isOnDevice(file) else { return action() }
        isDownloading = true
        Task {
            let hasArrived = await library.waitUntilOnDevice(file)
            isDownloading = false
            hasNotArrived = !hasArrived
            if hasArrived { action() }
        }
    }
}

/// Prints a PDF with the system's print panel.
@MainActor
enum BoonPrinter {
    static func print(_ file: URL) {
        #if os(macOS)
        guard let document = PDFDocument(url: file),
              let operation = document.printOperation(for: .shared, scalingMode: .pageScaleToFit, autoRotate: true)
        else { return }
        operation.runModal(for: NSApp.keyWindow ?? NSWindow(), delegate: nil, didRun: nil, contextInfo: nil)
        #else
        let controller = UIPrintInteractionController.shared
        controller.printingItem = file
        controller.present(animated: true)
        #endif
    }
}

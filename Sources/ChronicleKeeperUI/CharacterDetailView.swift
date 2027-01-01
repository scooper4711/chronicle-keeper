import ChronicleKeeperAccount
import ChronicleKeeperKit
import ChronicleKeeperLedgerUI
import ChronicleKeeperSkinUI
import PaintedSkins
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// One character: level and XP, reputation, the user's own notes and settings, and every adventure played.
struct CharacterDetailView: View {
    let record: CharacterRecord
    let store: CharacterStore

    var body: some View {
        ScrollView {
            // Two columns when wide: the header, adventures and boons; the banners, ledger and notes. Without
            // banners (Starfinder 2e) the header spans both; without a ledger, the adventures do.
            PageColumnsLayout(spacing: 24) {
                CharacterHeader(record: record, store: store)
                    .edged(.subject).levelRibbon(record.level.level)
                if record.campaign.showsReputation {
                    ReputationGrid(summary: record.summary, claimable: store.claimableRewards(for: record.id))
                } else {
                    Color.clear.frame(height: 0)
                }
                AdventuresTable(record: record, store: store)
                if CampaignRules(campaign: record.campaign).hasLedger {
                    WealthSection(record: record, store: store) { progress in
                        let sheet = SessionSheet(session: progress.session, record: record, store: store)
                        return AnyView(SheetFundsNote(sheet: sheet))
                    }
                } else {
                    Color.clear.frame(height: 0)
                }
                BoonsSection(
                    boons: store.roster.boons(for: record.id), claimable: store.claimableRewards(for: record.id),
                    store: store)
                CharacterSettingsForm(record: record, store: store)
            }
            .modifier(PageRoom())
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .skinnedPage()
        .navigationTitle(record.name)
        .navigationDestination(for: SessionRoute.self) { route in
            SessionDetailView(characterID: record.id, route: route, store: store)
        }
        #if os(iOS)
        // The header already shows the name large.
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// Portrait, name, number, campaign and level, with a badge when the character has enough XP to level up.
struct CharacterHeader: View {
    let record: CharacterRecord
    let store: CharacterStore
    @Environment(AccountSession.self) private var session
    @Environment(\.portraits) private var portraits
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var choosesPortrait = false
    @State private var choosesPhoto = false
    @State private var photo: PhotosPickerItem?
    @State private var hasClipboardImage = false

    var body: some View {
        arrangement
        .fileImporter(isPresented: $choosesPortrait, allowedContentTypes: [.image]) { result in
            if case .success(let url) = result { savePortrait(from: url) }
        }
        .photosPicker(isPresented: $choosesPhoto, selection: $photo, matching: .images)
        .onChange(of: photo) { _, item in Task { await savePortrait(from: item) } }
        .task { await watchClipboard() }
    }

    /// The portrait, the facts and the pennant side by side; at the accessibility text sizes the facts go under the
    /// other two, where a name has the page's width (#236).
    @ViewBuilder private var arrangement: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    portrait
                    Spacer()
                    pennant
                }
                facts
            }
        } else {
            HStack(alignment: .top, spacing: 16) {
                portrait
                facts
                pennant
            }
        }
    }

    private var portrait: some View {
        PortraitButton(
            record: record,
            choose: { choosesPortrait = true },
            drop: dropPortrait,
            choices: { portraitMenu }
        )
        .contextMenu { portraitMenu }
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(record.name).font(.title.bold()).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("character-name")
            Text("\(record.campaign.displayName) · \(record.id)")
                .monospacedDigit().quiet()
            LevelSummary(level: record.level)
            if record.unreportedCount > 0 {
                Label(UnreportedText.totalsNote(count: record.unreportedCount), systemImage: "clock")
                    .font(.caption).alerting(.unreported)
                    .accessibilityIdentifier("unreported-totals")
            }
            if let sheet = CharacterSheet.of(record, in: store) {
                CharacterSheetOpenButton(sheet: sheet, store: store, title: sheet.headerTitle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var pennant: some View {
        LevelRibbonPlace(level: record.level.level)
            .padding(.top, -18)
    }

    private var editor: PortraitEditor {
        PortraitEditor(number: record.id, store: store, portraits: portraits)
    }

    /// The clipboard and Demiplane when they have a picture, then Photos or Files on the iPhone and iPad, or a file
    /// on the Mac.
    @ViewBuilder private var portraitMenu: some View {
        if hasClipboardImage {
            Button("Paste Image") { editor.paste(from: SystemPasteboard.general) }
        }
        if let sheet = DemiplanePortraitSource.sheetURL(
            from: record.settings.characterSheetURL, isDemo: session.isDemo) {
            Button("Use Demiplane Portrait") {
                Task { await editor.usePortrait(fromSheet: sheet, source: .forApp) }
            }
        }
        #if os(iOS)
        Button("Choose from Photos…") { choosesPhoto = true }
        Button("Choose from Files…") { choosesPortrait = true }
        #else
        Button("Choose Portrait…") { choosesPortrait = true }
        #endif
        if !record.settings.portraitFileName.isEmpty {
            Button("Remove Portrait", role: .destructive, action: editor.remove)
        }
    }

    /// Follows the clipboard while the header is on screen, since another app can copy a picture beside this one
    /// on an iPad. The change count is cheap to read and never asks the user for permission to paste.
    private func watchClipboard() async {
        let pasteboard = SystemPasteboard.general
        var seen: Int?
        while !Task.isCancelled {
            if seen != pasteboard.changeCount {
                seen = pasteboard.changeCount
                hasClipboardImage = pasteboard.hasImage
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func dropPortrait(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        _ = provider.loadDataRepresentation(for: .image) { data, _ in
            guard let data else { return }
            Task { @MainActor in editor.save(data) }
        }
        return true
    }

    private func savePortrait(from item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
        photo = nil
        editor.save(data)
    }

    private func savePortrait(from url: URL) {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return }
        editor.save(data)
    }
}

extension DemiplanePortraitSource {
    static let forApp = DemiplanePortraitSource(http: URLSessionHTTPClient())
}

/// The portrait in the header, which says what clicking it does: on hover, or while a picture is dragged over it.
struct PortraitButton<Choices: View>: View {
    let record: CharacterRecord
    let choose: () -> Void
    let drop: ([NSItemProvider]) -> Bool
    @ViewBuilder let choices: () -> Choices
    @State private var isHovered = false
    @State private var isDropTarget = false

    var body: some View {
        control
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .onDrop(of: [.image, .fileURL], isTargeted: $isDropTarget, perform: drop)
            .animation(.easeOut(duration: 0.15), value: isHovered || isDropTarget)
            .help("Choose a portrait, drop a picture here, or right-click to paste one")
            .accessibilityLabel(record.settings.portraitFileName.isEmpty ? "Choose Portrait" : "Change Portrait")
    }

    /// A tap offers Photos or Files on the iPhone and iPad; a click opens a file on the Mac.
    @ViewBuilder private var control: some View {
        #if os(iOS)
        Menu(content: choices) { face }.menuStyle(.button)
        #else
        Button(action: choose) { face }
        #endif
    }

    @Environment(\.skin) private var skin
    /// Smaller where a painted frame and its edge need the room.
    private var side: CGFloat { skin.id == .flat ? 96 : 80 }

    private var face: some View {
        PortraitView(record: record, side: side)
            .overlay { if isHovered || isDropTarget { hint } }
    }

    private var hintText: String {
        if isDropTarget { return "Drop Picture" }
        return record.settings.portraitFileName.isEmpty ? "Choose…" : "Change…"
    }

    private var hint: some View {
        VStack(spacing: 4) {
            Image(systemName: isDropTarget ? "square.and.arrow.down" : "camera.fill").font(.title2)
            Text(hintText)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: 96 / 5))
        .transition(.opacity)
    }
}

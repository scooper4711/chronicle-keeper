import ChronicleKeeperAccount
import ChronicleKeeperKit
import ChronicleKeeperSkinUI
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

/// The character's sheet (R3.3, #82): a link or a file, whichever was given last. Empty, it takes a pasted link or
/// a chosen file; a link shows its site, a file its name, kind and the day it was added, as a file is a snapshot.
/// A link or a file can be dropped on it. Replacing or removing a file asks first. Chronicle Keeper is the record:
/// it never takes its data from the sheet.
struct CharacterSheetRow: View {
    let record: CharacterRecord
    let store: CharacterStore
    @FocusState private var isEditingLink: Bool
    @State private var choosesFile = false
    @State private var change: CharacterSheetChange?
    @State private var isTargeted = false

    private var file: CharacterSheetFile? { store.characterSheetFiles[record.id] }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Character Sheet").font(.subheadline).quiet()
            content
        }
        // The drop highlight reaches past the row, which stays in line with the form's other fields.
        .padding(4)
        .background(isTargeted ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
        .padding(-4)
        .dropDestination(for: URL.self) { urls, _ in take(urls) } isTargeted: { isTargeted = $0 }
        .fileImporter(isPresented: $choosesFile, allowedContentTypes: [.pdf, .json]) { result in
            if case .success(let url) = result { propose(.file(url)) }
        }
        .confirmationDialog(
            change?.title ?? "", isPresented: isAsking, titleVisibility: .visible, presenting: change
        ) { change in
            Button(change.button, role: .destructive) { apply(change) }
            Button("Cancel", role: .cancel) { /* The dialog closes by itself. */ }
        } message: { _ in
            Text(file.map(CharacterSheetText.replacedFile) ?? "")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("character-sheet-row")
    }

    @ViewBuilder private var content: some View {
        if let file {
            fileRow(file)
        } else if let link = record.settings.characterSheetURL, !isEditingLink {
            linkRow(link)
        } else {
            emptyRow
        }
    }

    // MARK: - The three states

    private var emptyRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { linkField; chooseButton }
            VStack(alignment: .leading, spacing: 8) { linkField; chooseButton }
        }
    }

    private var linkField: some View {
        TextField("Character sheet link", text: linkBinding, prompt: Text("Pathbuilder or Demiplane link"))
            .modifier(SkinnedField())
            .focused($isEditingLink)
            .textContentType(.URL)
            .autocorrectionDisabled()
            .accessibilityIdentifier("character-sheet-link")
    }

    private var chooseButton: some View {
        Button("Choose File…") { choosesFile = true }
            .buttonStyle(.bordered).controlSize(.small).fixedSize()
            .help("A PDF of the character, or a Foundry export (JSON)")
    }

    private func linkRow(_ link: URL) -> some View {
        HStack(spacing: 8) {
            Label(CharacterSheetSite.name(of: link), systemImage: "link")
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            CharacterSheetOpenButton(sheet: .link(link), store: store, title: "Open")
                .buttonStyle(.bordered).controlSize(.small)
            Menu {
                Button { isEditingLink = true } label: { Label("Edit Link", systemImage: "pencil") }
                Button { choosesFile = true } label: { Label("Choose File Instead…", systemImage: "doc") }
                Button(role: .destructive) { store.update(record.id) { $0.characterSheetLink = "" } } label: {
                    Label("Remove", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.button).buttonStyle(.borderless).fixedSize()
            .accessibilityLabel("More for the character sheet")
        }
    }

    private func fileRow(_ file: CharacterSheetFile) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Label(file.name, systemImage: file.kind == .pdf ? "doc.richtext" : "doc.text")
                    .lineLimit(1).truncationMode(.middle)
                Text(CharacterSheetText.caption(of: file)).font(.caption).quiet()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            CharacterSheetOpenButton(sheet: .file(file), store: store, title: file.kind == .pdf ? "Open" : "Share")
                .buttonStyle(.bordered).controlSize(.small)
            Menu {
                Button { choosesFile = true } label: { Label("Replace…", systemImage: "arrow.triangle.2.circlepath") }
                ShareLink(item: file.url) { Label("Share", systemImage: "square.and.arrow.up") }
                Button(role: .destructive) { propose(.remove) } label: { Label("Remove…", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.button).buttonStyle(.borderless).fixedSize()
            .accessibilityLabel("More for the character sheet")
        }
    }

    // MARK: - Changes

    /// Typing a link goes into the settings as it is typed, as before; the row shows the link once the field
    /// loses focus.
    private var linkBinding: Binding<String> {
        Binding(
            get: { record.settings.characterSheetLink },
            set: { link in store.update(record.id) { $0.characterSheetLink = link } })
    }

    private var isAsking: Binding<Bool> {
        Binding { change != nil } set: { if !$0 { change = nil } }
    }

    /// One link or one file; several, or a file of another kind, are refused.
    private func take(_ urls: [URL]) -> Bool {
        guard urls.count == 1 else { return false }
        let url = urls[0]
        if url.isFileURL {
            guard CharacterSheetFile.Kind(fileName: url.lastPathComponent) != nil else { return false }
            propose(.file(url))
        } else {
            propose(.link(url.absoluteString))
        }
        return true
    }

    /// A change that replaces or removes a file asks first; any other is made at once.
    private func propose(_ proposed: CharacterSheetChange) {
        if file == nil { apply(proposed) } else { change = proposed }
    }

    private func apply(_ change: CharacterSheetChange) {
        switch change {
        case .file(let url):
            do {
                let data = try PickedFile.data(at: url)
                store.attachCharacterSheet(data, named: url.lastPathComponent, characterNumber: record.id)
            } catch {
                store.reportFailure(error)
            }
        case .link(let link):
            store.useCharacterSheetLink(link, characterNumber: record.id)
        case .remove:
            store.removeCharacterSheet(characterNumber: record.id)
        }
    }
}

/// A character's sheet as the header and the row open it.
enum CharacterSheet {
    case link(URL)
    case file(CharacterSheetFile)

    /// The header's button does what the row's does: opens a link or a PDF, shares a Foundry export.
    var headerTitle: String {
        if case .file(let file) = self, file.kind == .foundryExport { return "Share Character Sheet" }
        return "Open Character Sheet"
    }

    /// The character's sheet: its file, or else its link.
    @MainActor
    static func of(_ record: CharacterRecord, in store: CharacterStore) -> CharacterSheet? {
        if let file = store.characterSheetFiles[record.id] { return .file(file) }
        return record.settings.characterSheetURL.map { .link($0) }
    }
}

/// Opens a character's sheet: a link in the browser, a PDF in the app's viewer once iCloud has brought it to this
/// device. A Foundry export is shared instead, as nothing on an iPhone can usefully show one.
struct CharacterSheetOpenButton: View {
    let sheet: CharacterSheet
    let store: CharacterStore
    let title: String
    @Environment(\.openURL) private var openURL
    @State private var preview: URL?

    var body: some View {
        switch sheet {
        case .link(let link):
            Button(title) { openURL(link) }
        case .file(let file) where file.kind == .pdf:
            Button(title) { open(file.url) }.quickLookPreview($preview)
        case .file(let file):
            ShareLink(item: file.url) { Text(title) }
        }
    }

    private func open(_ url: URL) {
        Task {
            guard await store.chronicleLibrary?.waitUntilOnDevice(url) ?? true else { return }
            preview = url
        }
    }
}

/// What the user asked to do to a character's sheet, while they are asked whether it replaces or removes a file.
enum CharacterSheetChange: Identifiable {
    case file(URL)
    case link(String)
    case remove

    var id: String {
        switch self {
        case .file(let url): "file:\(url.absoluteString)"
        case .link(let link): "link:\(link)"
        case .remove: "remove"
        }
    }

    var title: String { self == .remove ? "Remove the Character Sheet?" : "Replace the Character Sheet?" }
    var button: String { self == .remove ? "Remove" : "Replace" }
}

extension CharacterSheetChange: Equatable {}

/// The words for a character's sheet file.
enum CharacterSheetText {
    /// "Foundry export · added Dec 7, 2026".
    static func caption(of file: CharacterSheetFile) -> String {
        guard let added = file.addedAt else { return file.kind.displayName }
        return "\(file.kind.displayName) · added \(added.formatted(date: .abbreviated, time: .omitted))"
    }

    /// What a replacement or a removal says it will remove.
    static func replacedFile(_ file: CharacterSheetFile) -> String {
        "\(file.name) (\(caption(of: file))) will be removed from the app and from iCloud Drive."
    }
}

/// A file the user picked or dropped, read while the app may. The read is coordinated, so a file in iCloud Drive
/// that isn't on this device yet is brought down first.
enum PickedFile {
    static func data(at url: URL) throws -> Data {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        var coordinationError: NSError?
        var result: Result<Data, Error> = .failure(PickedFileError(name: url.lastPathComponent))
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { readable in
            result = Result { try Data(contentsOf: readable) }
        }
        guard coordinationError == nil, case .success(let data) = result else {
            throw PickedFileError(name: url.lastPathComponent)
        }
        return data
    }
}

/// A picked file that couldn't be read: one the app wasn't let open, or that iCloud couldn't bring down.
struct PickedFileError: LocalizedError {
    let name: String

    var errorDescription: String? {
        "Reading the character sheet \(name) failed: the file couldn't be opened. If it is in iCloud Drive, "
            + "download it in Files and try again."
    }
}

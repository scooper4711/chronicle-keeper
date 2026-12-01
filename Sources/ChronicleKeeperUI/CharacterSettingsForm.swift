import ChronicleKeeperKit
import PaintedSkins
import SwiftUI

/// What the user adds about a character: starting level, default track, a character sheet link and notes.
/// A refresh never touches these.
struct CharacterSettingsForm: View {
    let record: CharacterRecord
    let store: CharacterStore
    @Environment(\.portraits) private var portraits
    @Environment(\.skin) private var skin
    @State private var isReadingPortrait = false

    var body: some View {
        CollapsibleSection("Your Notes and Corrections", id: "notes", spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 24) { startingLevel.fixedSize(); defaultTrack.fixedSize() }
                VStack(alignment: .leading, spacing: 10) { startingLevel; defaultTrack }
            }
            TextField("Character sheet link", text: binding(\.characterSheetLink),
                      prompt: linkPrompt)
                .modifier(SkinnedField())
            if let sheet = DemiplanePortraitSource.sheetURL(from: record.settings.characterSheetURL) {
                Button("Use Portrait from Demiplane") { usePortrait(from: sheet) }
                    .disabled(isReadingPortrait)
            }
            notesEditor
        }
        // Painted, the frame is as wide as the page's other sections.
        .frame(maxWidth: skin.id == .flat ? 520 : .infinity, alignment: .leading)
    }

    @ViewBuilder private var startingLevel: some View {
        if startingLevels.count > 1 {
            LabeledContent("Starting level") {
                Picker("Starting level", selection: binding(\.startingLevel)) {
                    ForEach(startingLevels, id: \.self) { Text("Level \($0)").tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
            .help("The level the character began play at; Paizo allows 1st, 3rd, 5th or 7th")
        }
    }

    /// Labeled outside the picker: a menu picker on iOS shows only its value.
    private var defaultTrack: some View {
        LabeledContent("Default track") {
            Picker("Default track", selection: binding(\.defaultTrack)) {
                ForEach(Track.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
        }
        .help("The track for sessions that don't show which track they were played on")
    }

    /// Several lines on every platform, where a growing text field opens at the height of one on the Mac.
    private var notesEditor: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Notes").font(.subheadline).quiet()
            TextEditor(text: binding(\.notes))
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(height: 140)
                .skinFace(.field) {
                    $0.background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
                        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
                }
                .accessibilityLabel("Notes")
        }
    }

    /// The system's gray is lost on a painted field.
    private var linkPrompt: Text {
        let words = Text("https://… (Pathbuilder, Demiplane, Foundry, a PDF)")
        return skin.id == .flat ? words : words.foregroundStyle(Color.primary.opacity(0.7))
    }

    private func usePortrait(from sheet: URL) {
        isReadingPortrait = true
        Task {
            let editor = PortraitEditor(number: record.id, store: store, portraits: portraits)
            await editor.usePortrait(fromSheet: sheet, source: .forApp)
            isReadingPortrait = false
        }
    }

    private var startingLevels: [Int] {
        CampaignRules(campaign: record.campaign).startingLevels
    }

    private func binding<Value>(_ path: WritableKeyPath<CharacterSettings, Value>) -> Binding<Value> {
        Binding(
            get: { record.settings[keyPath: path] },
            set: { value in store.update(record.id) { $0[keyPath: path] = value } })
    }
}

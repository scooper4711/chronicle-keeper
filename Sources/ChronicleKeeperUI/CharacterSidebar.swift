import ChronicleKeeperKit
import ChronicleKeeperSkinUI
import PaintedSkins
import SwiftUI

/// Every character, grouped by campaign, sorted and filtered as the toolbar's menu and the search field say (R3.10).
struct CharacterSidebar: View {
    let roster: CharacterRoster
    /// The free rewards each character may claim, by character number: a character with some has a sparkle.
    var claimable: [String: [ClaimableReward]] = [:]
    @Binding var selection: CharacterRecord.ID?
    private let choices = CharacterListChoices()
    @State private var searchText = ""

    var body: some View {
        let filter = choices.filter(searchText: searchText)
        let sections = roster.sections(sortedBy: choices.sort, filter: filter)
        List(selection: $selection) {
            ForEach(sections) { section in
                let campaign = section.campaign
                Section {
                    ForEach(section.characters) { record in
                        CharacterRow(record: record, claimable: claimable[record.id] ?? [])
                            .modifier(SkinnedCharacterRow(isSelected: selection == record.id))
                            .skinned(for: campaign.skinGame)
                            .tag(record.id)
                    }
                } header: {
                    CampaignHeader(name: campaign.displayName).skinned(for: campaign.skinGame)
                }
            }
            if filter.isNarrowing && !sections.isEmpty {
                // The menu's filled icon is in the iPad's "⋯", so the list says it too.
                HiddenCharactersNote { choices.clear() }
            }
            if !roster.unmatchedSessions.isEmpty || !roster.unmatchedBoons.isEmpty {
                Section {
                    if !roster.unmatchedSessions.isEmpty {
                        unmatched("\(roster.unmatchedSessions.count) sessions belong to no character on your "
                                  + "Summary tab")
                    }
                    ForEach(roster.unmatchedBoons) { boon in
                        unmatched("Boon \(boon.name) for \(boon.characterName): no single character has that name")
                    }
                } header: {
                    Text("Not Matched").skinInk(on: .background)
                }
            }
        }
        .overlay {
            if sections.isEmpty && !roster.characters.isEmpty {
                NoMatchingCharacters { searchText = ""; choices.clear() }
            }
        }
        .searchable(text: $searchText, placement: .sidebar, prompt: "Name or number")
        .toolbar {
            ToolbarItem(placement: menuPlacement) { CharacterListMenu(games: roster.campaigns, choices: choices) }
        }
        .navigationTitle("Characters")
        .modifier(SkinnedSidebar())
    }

    /// On the iPad the sidebar's bar has room for one button beside the Account menu: the menu goes into its "⋯"
    /// so Who Can Play… keeps that place. The iPhone's bar and the Mac's toolbar have room for it.
    private var menuPlacement: ToolbarItemPlacement {
        #if os(iOS)
        // The iPad's sidebar column has the compact size class like an iPhone, so the device decides.
        UIDevice.current.userInterfaceIdiom == .pad ? .secondaryAction : .automatic
        #else
        .automatic
        #endif
    }

    private func unmatched(_ text: String) -> some View {
        Label(text, systemImage: "questionmark.circle")
            .quiet()
            .font(.caption)
            .modifier(UnmatchedPaint())
    }
}

/// A row that belongs to no game lies on the list's own ground.
private struct UnmatchedPaint: ViewModifier {
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        if skin.id == .flat {
            content
        } else {
            content.skinInk(on: .background).listRowBackground(Color.clear)
        }
    }
}

/// A campaign over its characters, in its own game's skin.
private struct CampaignHeader: View {
    let name: String

    var body: some View {
        Text(name)
            .modifier(HeaderRoom())
            .skinFace(.listHeader) { $0 }
    }
}

/// A painted header runs the list's width.
private struct HeaderRoom: ViewModifier {
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        if skin.id == .flat {
            content
        } else {
            content.font(.subheadline.bold())
                .padding(.vertical, 6).padding(.horizontal, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .listRowInsets(EdgeInsets())
        }
    }
}

/// A character's row as its game paints it.
private struct SkinnedCharacterRow: ViewModifier {
    let isSelected: Bool
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        content
            .padding(.vertical, skin.id == .flat ? 0 : 7)
            .padding(.horizontal, room)
            .listRowInsets(skin.id == .flat ? nil : EdgeInsets(top: 2, leading: 16, bottom: 2, trailing: 16))
            .skinListRow(isSelected ? .selected : .waiting) { $0 }
            .listRowSeparator(skin.id == .flat ? .automatic : .hidden)
    }

    /// Starship's plates are hexagons, whose points take more room than a stone's ends.
    private var room: CGFloat {
        switch skin.id {
        case .flat: 0
        case .starship: 18
        default: 6
        }
    }
}

/// The ground the two games' sections lie on.
private struct SkinnedSidebar: ViewModifier {
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        if skin.id == .flat {
            content
        } else {
            content
                #if os(iOS)
                .listStyle(.plain)
                .listSectionSpacing(0)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .skinnedPage()
        }
    }
}

/// A character's portrait, name, number and level. At the accessibility text sizes the name goes under the portrait
/// and its badges, with the row's whole width, since it was cut to a few letters beside them (#246).
struct CharacterRow: View {
    let record: CharacterRecord
    var claimable: [ClaimableReward] = []
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group { if typeSize.isAccessibilitySize { stacked } else { beside } }
            .padding(.vertical, 2)
            .accessibilityElement(children: .combine)
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) { portrait; badges }
            // VoiceOver says the name before the badges, as in the usual row.
            name.fixedSize(horizontal: false, vertical: true).accessibilitySortPriority(1)
            facts
        }
    }

    private var beside: some View {
        HStack(spacing: 10) {
            portrait
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) { name.lineLimit(1); badges }
                facts
            }
        }
    }

    private var portrait: some View { PortraitView(record: record, side: 36) }

    private var name: some View { Text(record.name).font(.headline) }

    @ViewBuilder private var badges: some View {
        if !claimable.isEmpty {
            // Still, as a sidebar full of shimmer would be restless.
            SparkleSymbol(isStill: true).font(.caption)
                .help(ClaimText.summary(of: claimable))
                .accessibilityLabel(ClaimText.summary(of: claimable))
        }
        if record.unreportedCount > 0 {
            UnreportedBadge(isCompact: true, help: UnreportedText.totalsNote(count: record.unreportedCount))
        }
    }

    @ViewBuilder private var facts: some View {
        Text(record.id).font(.caption).quiet().monospacedDigit()
        LevelSummary(level: record.level, compact: true)
    }
}

/// "Lv 5 · 7/12 XP" with a bar showing the way to the next level.
struct LevelSummary: View {
    let level: CharacterLevel
    var compact = false
    @Environment(\.skin) private var skin

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Lv \(level.level) · \(XPText.of(level.xpIntoLevel))/\(XPText.of(level.xpPerLevel)) XP")
                .font(compact ? .caption : .subheadline)
                .monospacedDigit()
            ProgressGauge(value: level.fractionIntoLevel, width: gaugeWidth)
                .accessibilityLabel("Progress to level \(level.level + 1)")
        }
    }

    private var gaugeWidth: CGFloat {
        guard compact else { return 260 }
        return skin.id == .flat ? 120 : 160
    }
}

/// What the sidebar says when the search and the filters leave no character, with the way back.
private struct NoMatchingCharacters: View {
    let clear: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("No Matching Characters", systemImage: "line.3.horizontal.decrease.circle")
        } description: {
            Text("No character matches the search, the games shown and the levels chosen.")
        } actions: {
            Button("Show All Characters", action: clear)
        }
        .skinInk(on: .background)
    }
}

/// The quiet line under the list while a game is hidden or the levels are limited, with the way back (R3.10).
private struct HiddenCharactersNote: View {
    let clear: () -> Void

    var body: some View {
        HStack {
            Text("Some characters are hidden.").font(.caption).quiet()
            Spacer()
            Button("Show All Characters", action: clear).font(.caption)
        }
        .modifier(UnmatchedPaint())
    }
}

import ChronicleKeeperKit
import ChronicleKeeperSkinUI
import PaintedSkins
import SwiftUI

/// Paizo's own reputation and Fame totals, as the Summary tab shows them. Folded, one line in the factions'
/// abbreviations ("EA 12 · GA 4 · Fame 56"); whether it is folded is kept for every character, as for the other
/// sections, under `section.reputation.collapsed`.
struct ReputationGrid: View {
    let summary: CharacterSummary
    /// The free rewards the character may claim; a faction's tile sparkles for the ones its reputation earned.
    var claimable: [ClaimableReward] = []
    @AppStorage("section.reputation.collapsed") private var isCollapsed = false

    @Environment(\.skin) private var skin
    private var isPainted: Bool { skin.id != .flat }
    /// Painted, three fit across a phone.
    private var columns: [GridItem] {
        isPainted ? [GridItem(.adaptive(minimum: 112))] : [GridItem(.adaptive(minimum: 150), alignment: .leading)]
    }
    /// The statuses reputation earns in the character's campaign (R2.10); Fame and Total Reputation earn none.
    private var ladder: ReputationLadder { CampaignRules(campaign: summary.campaign).reputationLadder }
    /// Room for the status line where the campaign has statuses, on every tile so the grid stays even.
    private var tileHeight: CGFloat { ladder.isEmpty ? 120 : 136 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CollapsibleTitle("Reputation", isCollapsed: $isCollapsed).skinInk(on: .background)
                .padding(.leading, isPainted ? 20 : 0)
            if summary.factions.isEmpty && summary.standing.isEmpty {
                Text("paizo.com shows no reputation for this character yet.")
                    .quiet().skinInk(on: .background)
            } else if isCollapsed {
                folded
            } else {
                tiles
            }
        }
    }

    /// One line in the abbreviations; VoiceOver reads the full names.
    private var folded: some View {
        Text(FactionAbbreviation.summary(of: summary)).font(.callout).monospacedDigit()
            .skinInk(on: .background)
            .padding(.leading, isPainted ? 20 : 0)
            .accessibilityLabel((summary.factions + summary.standing).map { "\($0.name) \($0.value)" }
                .joined(separator: ", "))
    }

    private var tiles: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(Array(summary.factions.enumerated()), id: \.element.name) { place, value in
                ReputationTile(value: value, height: tileHeight, status: ladder.status(for: value.value),
                               position: place)
                    .help(ladder.distanceToNextStatus(from: value.value))
                    .accessibilityHint(ladder.distanceToNextStatus(from: value.value))
                    .overlay(alignment: .topTrailing) {
                        ClaimSparkle(rewards: claimable.filter { $0.faction == value.name }).padding(8)
                    }
            }
            ForEach(Array(summary.standing.enumerated()), id: \.element.name) { place, value in
                ReputationTile(value: value, height: tileHeight, position: summary.factions.count + place)
            }
        }
    }
}

/// A narrow tile: the faction's symbol, faded, fills its middle, and the number, the name and the status the
/// reputation has earned ("Liked"; empty where there is none) sit centered over it.
struct ReputationTile: View {
    let value: NamedValue
    let height: CGFloat
    var status = ""
    /// Its place among the tiles: painted banners alternate in color.
    var position = 0

    var body: some View {
        SkinStanding(SkinStandingWords(number: "\(value.value)", name: value.name, status: status),
                     position: position) {
            FactionSymbol(faction: value.name, size: 26) // the height tabletop-kit gives a standing's symbol
        } flat: {
            tile
        }
    }

    private var tile: some View {
        VStack(spacing: 2) {
            Text("\(value.value)").font(.largeTitle.bold()).monospacedDigit()
            Text(value.name).font(.callout).multilineTextAlignment(.center)
            if !status.isEmpty {
                // Bold and in the text color: gray is lost over the symbol.
                Text(status).font(.footnote.bold())
            }
        }
        .padding(.horizontal, 6)
        .frame(width: 140, height: height)
        .accessibilityElement(children: .combine)
        .background { FactionSymbol(faction: value.name, size: 100).opacity(0.3) }
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

extension Campaign {
    /// Starfinder Society (2nd Edition) has no factions.
    var showsReputation: Bool { self != .starfinder2 }
}

import ChronicleKeeperAccount
import ChronicleKeeperKit
import ChronicleKeeperSkinUI
import SwiftUI

/// The pieces of a session's row, shared by the grid and the two-line layout.
@MainActor
struct AdventureCells {
    let progress: SessionProgress
    let record: CharacterRecord
    let store: CharacterStore
    /// Whether the line under the title starts with the Chronicle's number, where the table has no column for it.
    var showsNumberUnderTitle = false

    private var session: PlayedSession { progress.session }

    /// The session's chronicle sheet, for its button and for a PDF dropped on the row (R1.13).
    var sheet: SessionSheet { SessionSheet(session: session, record: record, store: store) }

    var date: some View {
        SessionDateCell(date: progress.date, eventName: session.eventName)
            .accessibilityIdentifier("session-date")
    }

    /// The level the credit landed at: "3", or "3*" when it was a held Chronicle (see `progressCell` for how far
    /// into that level it left the character).
    var level: some View {
        let isMarked = progress.isOutOfLevelRange || progress.wasHeld || progress.countsBelowLevel
        return Text(isMarked ? "\(progress.creditLevel)*" : "\(progress.creditLevel)")
            .monospacedDigit()
            .help(SessionExplanation.heldChronicle(progress))
            .accessibilityLabel(progress.countsBelowLevel
                ? SessionExplanation.heldChronicle(progress)
                : progress.waitsForLevel != nil
                ? SessionFactText.level(progress)
                : isMarked
                ? "Credited at level \(progress.creditLevel): played at level \(progress.levelWhenPlayed), "
                    + (progress.pregenLevel.map { "as a level \($0) pregen" } ?? "outside the adventure's level range")
                : "Level \(progress.creditLevel) when played")
    }

    /// "10/12" with a short progress bar, matching the sidebar's level summary but sized for a table row; a dash
    /// for a held Chronicle that hasn't applied yet, which moved the character nowhere.
    @ViewBuilder
    var progressCell: some View {
        if progress.waitsForLevel == nil {
            appliedProgress
        } else {
            Text("–").font(.caption2).quiet().accessibilityLabel("Not applied yet")
        }
    }

    private var appliedProgress: some View {
        let perLevel = record.level.xpPerLevel
        return VStack(alignment: .leading, spacing: 1) {
            Text("\(XPText.of(progress.creditProgress))/\(XPText.of(perLevel))").font(.caption2).monospacedDigit()
            ProgressGauge(value: min(progress.creditProgress / perLevel, 1), width: 70)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(XPText.of(progress.creditProgress)) of \(XPText.of(perLevel)) XP into the level")
    }

    /// The adventure's title, which opens the session's details (`SessionDetailView`), and its chronicle sheet.
    /// A session paizo.com doesn't list yet is in another color, says so under its title and has a badge (R1.14).
    var title: some View {
        HStack(alignment: .top, spacing: 4) {
            NavigationLink(value: SessionRoute(sessionID: progress.id)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(progress.titleWithLevels)
                        .lineLimit(2).multilineTextAlignment(.leading)
                        .modifier(TitleInk(isReported: session.isReported))
                    if let status {
                        Text(status).font(.caption).quiet()
                            .accessibilityIdentifier("session-status")
                    }
                }
            }
            .buttonStyle(.plain)
            .help("Show everything about this session")
            .accessibilityHint("Shows the session's details")
            .accessibilityIdentifier("session-details")
            if !session.isReported { UnreportedBadge() }
            if progress.duplicate != nil {
                if progress.isReplayed { ReplayBadge() } else { DuplicateBadge() }
            }
            ChronicleButton(sheet: sheet)
            ClaimSparkle(rewards: claimable)
        }
    }

    /// The Chronicle's number (#308), which the session's page lets the player change.
    var number: some View {
        Text(progress.chronicleNumber.map(String.init) ?? "–")
            .monospacedDigit()
            .accessibilityLabel(progress.chronicleNumber.map { "Chronicle number \($0)" } ?? "No Chronicle number")
            .accessibilityIdentifier("session-chronicle-number")
    }

    /// The small line right under the title: the Chronicle's number where it has no column, "GM credit" or that
    /// paizo.com doesn't list the session yet, and that it is a duplicate that doesn't count (R2.12).
    private var status: String? {
        let repeated = progress.duplicate.map { DuplicateText.caption($0, isReplayed: progress.isReplayed) }
        let number = showsNumberUnderTitle ? ChronicleNumberText.short(progress) : nil
        let parts = [number, kindOfCredit, repeated].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var kindOfCredit: String? {
        if !session.isReported { return UnreportedText.caption(added: sheet.reading?.addedAt) }
        return session.isGameMaster ? "GM credit" : nil
    }

    /// The free rewards this session earned that the character hasn't claimed (R3.9).
    var claimable: [ClaimableReward] {
        store.claimableRewards(for: record.id).filter { $0.sessionIDs.contains(progress.id) }
    }

    var reputation: some View {
        Text(session.reputation.map(XPText.of) ?? "—").monospacedDigit()
    }

    /// "Scenario · 4 XP · 2 Rep" (see `SessionCaption`), small and gray under the title in the grid.
    var caption: some View {
        Text(SessionCaption.text(for: progress, showsReputation: record.campaign.showsReputation))
            .font(.caption).quiet().monospacedDigit()
            .help(SessionExplanation.xp(progress))
    }

    /// The XP the Chronicle awards, as the Guide's rules give it (slow track already applied). "Progress" (see
    /// `progressCell`) shows what actually counted, which can be less when this was a held Chronicle (R2.7).
    var xpAwarded: some View {
        Text(XPText.of(progress.xp)).monospacedDigit().help(SessionExplanation.xp(progress))
    }

    /// What there is to say about that XP, such as "(not counted yet)"; nothing for an ordinary session.
    @ViewBuilder
    var xpNote: some View {
        let note = SessionCaption.note(on: progress)
        if !note.isEmpty {
            Text(note).help(SessionExplanation.xp(progress)).accessibilityIdentifier("xp-note")
        }
    }

    /// The Track column's menu, plain text in the table's rows.
    var trackMenu: some View {
        trackMenu { Text($0) }.fixedSize()
    }

    /// The same menu on the session's page, as a button there (#264).
    var trackButton: some View {
        trackMenu { ChoiceLabel($0) }.choiceButton()
    }

    private func trackMenu(@ViewBuilder label: (String) -> some View) -> some View {
        Menu {
            Picker("Track", selection: overrideBinding) {
                Text("Work It Out").tag(Track?.none)
                ForEach(Track.allCases, id: \.self) { Text($0.displayName).tag(Track?.some($0)) }
            }
            .pickerStyle(.inline)
        } label: {
            label(progress.track.displayName + (progress.trackSource == .override ? " •" : ""))
        }
        .accessibilityIdentifier("session-track")
        .help(TrackExplanation.of(progress.trackSource))
    }

    private var overrideBinding: Binding<Track?> {
        Binding(
            get: { record.settings.override(for: session)?.track },
            set: { track in
                store.update(record.id) { settings in
                    var override = settings.override(for: session) ?? SessionOverride()
                    override.track = track
                    settings.setOverride(override, for: session)
                }
            })
    }
}

/// Why a session counts on the track it does.
enum TrackExplanation {
    static func of(_ source: TrackSource) -> String {
        switch source {
        case .override: "You set this track."
        case .chronicle: "From the XP on the Chronicle Sheet."
        case .inferred: "Worked out from the reputation the session gave."
        case .campaignRule: "The campaign had no slow track when this was played."
        case .characterDefault: "The character's default track: the session doesn't show which track it was."
        }
    }
}

/// An adventure's title: a link, or in another color while paizo.com doesn't list the session (R1.14).
private struct TitleInk: ViewModifier {
    let isReported: Bool

    func body(content: Content) -> some View {
        if isReported {
            content.foregroundStyle(.tint)
        } else {
            content.alerting(.unreported)
        }
    }
}

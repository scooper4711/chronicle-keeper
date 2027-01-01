import ChronicleKeeperAccount
import ChronicleKeeperKit
import ChronicleKeeperSkinUI
import PaintedSkins
import SwiftUI

/// Where an adventure's title in the adventures table leads: that session's details.
struct SessionRoute: Hashable {
    let sessionID: SessionProgress.ID
}

/// One session, laid out like a message: the adventure as its subject, the Game Master as its sender, everything
/// the table's row abbreviates spelled out as its text, and the chronicle sheet below as its attachment.
struct SessionDetailView: View {
    let characterID: CharacterRecord.ID
    let route: SessionRoute
    let store: CharacterStore
    @Environment(\.dismiss) private var dismiss

    /// Looked up on every update, so a changed track or a refresh shows here too.
    private var record: CharacterRecord? { store.roster.characters.first { $0.id == characterID } }

    var body: some View {
        if let record, let progress = record.sessions.first(where: { $0.id == route.sessionID }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !progress.isReported { UnreportedBanner() }
                    if let duplicate = progress.duplicate {
                        DuplicateBanner(progress: progress, duplicate: duplicate, record: record, store: store)
                    }
                    SessionHeader(
                        progress: progress, characterName: record.name, cover: store.cover(of: progress.session))
                        .edged(.subject)
                    SkinnedDivider()
                    SessionFacts(cells: AdventureCells(progress: progress, record: record, store: store))
                        .edged(.note)
                    SkinnedDivider()
                    ChronicleSheetSection(
                        sheet: SessionSheet(session: progress.session, record: record, store: store))
                        .edged(.note)
                }
                .modifier(PageRoom())
                .frame(maxWidth: 700, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .skinnedPage()
            .navigationTitle(progress.session.adventure.shownTitle)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        } else if UnreportedSheet.id(ofKey: route.sessionID) != nil {
            // An unreported sheet that was deleted, or that went to its session: back to the character.
            Color.clear.onAppear { dismiss() }
        } else {
            ContentUnavailableView(
                "Session Not Found", systemImage: "envelope.open",
                description: Text("paizo.com no longer lists this session for this character."))
        }
    }
}

/// A line between the parts, which a painted page doesn't need: each part is on a sheet of its own.
private struct SkinnedDivider: View {
    @Environment(\.skin) private var skin

    var body: some View {
        if skin.id == .flat { Divider() }
    }
}

/// The top of the message: the adventure, who ran it and for which character, and when.
struct SessionHeader: View {
    let progress: SessionProgress
    let characterName: String
    /// The adventure's cover, once it has been looked up; the header does without one until then.
    let cover: URL?

    private var session: PlayedSession { progress.session }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                if let cover { CoverArt(url: cover, width: 72) }
                Text(progress.titleWithLevels)
                    .font(.title2.bold())
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .top, spacing: 12) {
                // Who ran an unreported session is paizo.com's to say: left out, not shown empty (R1.14).
                if session.isReported {
                    InitialsBadge(name: session.gameMaster, color: session.campaign.color)
                }
                VStack(alignment: .leading, spacing: 2) {
                    if session.isReported {
                        Text(session.gameMaster.isEmpty ? "No Game Master listed" : session.gameMaster)
                            .font(.headline)
                        Text(session.isGameMaster ? "Game Master · GM credit" : "Game Master")
                    }
                    Text("To: \(characterName)")
                }
                Spacer(minLength: 8)
                SessionDateCell(date: progress.date, eventName: session.eventName)
            }
            .font(.subheadline)
            .quiet()
        }
    }
}

/// A sender's initials in a circle, as a mail app shows someone without a picture.
struct InitialsBadge: View {
    let name: String
    let color: Color

    private var initials: String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
    }

    var body: some View {
        Text(initials.isEmpty ? "?" : initials)
            .font(.system(size: 16, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: 40, height: 40)
            .background(color.gradient, in: Circle())
            .accessibilityHidden(true)
    }
}

/// The text of the message: what the adventure was and how the session counted, one fact at a time.
struct SessionFacts: View {
    let cells: AdventureCells

    private var progress: SessionProgress { cells.progress }
    private var session: PlayedSession { progress.session }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Paizo's description of the product; an adventure known only from a catalog has none.
            if !session.adventure.summary.isEmpty, !session.adventure.productID.isEmpty {
                Text(session.adventure.summary).fixedSize(horizontal: false, vertical: true)
            }
            SessionFact("Adventure", text: SessionFactText.adventure(progress))
            SessionFact("Chronicle Number", note: ChronicleNumberText.note(progress, in: cells.record)) {
                ChronicleNumberField(progress: progress, record: cells.record, store: cells.store)
            }
            SessionFact(
                "Level", text: SessionFactText.level(progress),
                note: SessionExplanation.heldChronicle(progress))
            SessionFact("Track", note: TrackExplanation.of(progress.trackSource)) { cells.trackButton }
            if !progress.offeredPregenLevels.isEmpty {
                SessionFact("Played As") {
                    PlayedAsMenu(progress: progress, record: cells.record, store: cells.store)
                }
            }
            if CreditTimingMenu.offers(progress) {
                SessionFact("Applies") {
                    CreditTimingMenu(progress: progress, record: cells.record, store: cells.store)
                }
            }
            SessionFact("XP", text: SessionFactText.xp(progress), note: SessionExplanation.xp(progress))
            if progress.waitsForLevel == nil {
                SessionFact("Progress") { progressBar }
            } else {
                SessionFact("Progress", text: "Not applied yet")
            }
            if !SessionFactText.reputation(session).isEmpty {
                SessionFact("Reputation", text: SessionFactText.reputation(session))
            }
            if session.isReported {
                SessionFact("Points", text: SessionFactText.points(session.points))
                SessionFact("Event", text: SessionFactText.event(session))
            }
            if !session.notes.isEmpty {
                SessionFact("Notes on paizo.com", text: session.notes)
            }
            if !cells.claimable.isEmpty {
                SessionFact("Ready to Claim") { ClaimableRewardsList(rewards: cells.claimable) }
            }
        }
    }

    private var progressBar: some View {
        let perLevel = cells.record.level.xpPerLevel
        return VStack(alignment: .leading, spacing: 4) {
            Text(SessionFactText.progress(progress, perLevel: perLevel)).monospacedDigit()
            ProgressGauge(value: min(progress.creditProgress / perLevel, 1), width: 260)
                .accessibilityHidden(true)
        }
    }
}

/// One fact of a session: what it is, its value, and a sentence of explanation where the value needs one.
struct SessionFact<Value: View>: View {
    private let label: String
    private let note: String
    private let value: Value

    init(_ label: String, note: String = "", @ViewBuilder value: () -> Value) {
        self.label = label
        self.note = note
        self.value = value()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption.weight(.semibold)).quiet().textCase(.uppercase)
            value
            if !note.isEmpty {
                Text(note).font(.callout).quiet().fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

extension SessionFact where Value == Text {
    init(_ label: String, text: String, note: String = "") {
        self.init(label, note: note) { Text(text) }
    }
}

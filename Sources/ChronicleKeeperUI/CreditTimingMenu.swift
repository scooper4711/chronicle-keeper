import ChronicleKeeperKit
import SwiftUI

/// When a session below the level its credit waits for applies (R2.13): held until that level, as the Guide says, or
/// when it was played. A pregen's Chronicle or GM credit given to a 1st-level character has the Guide's own choice
/// instead: now, with gold as if at 1st level, or held.
struct CreditTimingMenu: View {
    let progress: SessionProgress
    let record: CharacterRecord
    let store: CharacterStore

    /// Whether the session has the choice: one that is or was held, or counts below its level. A pregen's Chronicle
    /// applied at once has it below the adventure's range, or where the range isn't known, since only the player can
    /// tell there (#265).
    static func offers(_ progress: SessionProgress) -> Bool {
        if progress.wasHeld || progress.countsBelowLevel || progress.isOutOfLevelRange { return true }
        let isRangeKnown = AdventureClassifier.levelRange(of: progress.session.adventure) != nil
        return progress.hasFirstLevelChoice && !isRangeKnown
    }

    var body: some View {
        Menu {
            Picker("Applies", selection: timing) {
                Text(early == .atOnce ? "Now, at Level 1" : "When Played").tag(early)
                Text("Hold Until Level \(heldLevel)").tag(CreditTiming.held)
            }
            .pickerStyle(.inline)
        } label: {
            ChoiceLabel(label)
        }
        .choiceButton()
        .accessibilityIdentifier("credit-timing")
    }

    private var label: String {
        if progress.wasHeld { return "Held until level \(heldLevel)" }
        return early == .atOnce ? "Now, at level 1" : "When played"
    }

    private var heldLevel: Int { progress.heldLevel ?? 1 }

    /// What "not held" means here.
    private var early: CreditTiming { progress.hasFirstLevelChoice ? .atOnce : .whenPlayed }

    private var timing: Binding<CreditTiming> {
        Binding(
            get: { progress.wasHeld ? .held : early },
            set: { timing in
                let key = progress.session.keyWithinCharacter
                store.update(record.id) { $0.wealth.setCreditTiming(timing, of: key) }
            })
    }
}

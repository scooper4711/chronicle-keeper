import ChronicleKeeperKit
import SwiftUI

/// When a credit given to a 1st-level character below the adventure's range applies (R2.13): now, with gold as if
/// at 1st level, or held until the level it would wait for. GM credit counts as a pregen at the adventure's lowest
/// level, so both have the choice.
struct CreditTimingMenu: View {
    let progress: SessionProgress
    let record: CharacterRecord
    let store: CharacterStore

    /// Whether the session has the choice: one that can have it, which reached the character at 1st level below
    /// the adventure's range. Where the range isn't known, the player knows it: any pregen above 1st level has
    /// the choice then (#265).
    static func offers(_ progress: SessionProgress) -> Bool {
        guard progress.creditTiming != nil, progress.levelWhenPlayed == 1 else { return false }
        if progress.isOutOfLevelRange { return true }
        let isRangeKnown = AdventureClassifier.levelRange(of: progress.session.adventure) != nil
        return !isRangeKnown && (progress.pregenLevel ?? 1) > 1
    }

    var body: some View {
        Menu {
            Picker("Applies", selection: timing) {
                Text("Now, at Level 1").tag(CreditTiming.atOnce)
                Text("Hold Until Level \(heldLevel)").tag(CreditTiming.held)
            }
            .pickerStyle(.inline)
        } label: {
            ChoiceLabel(progress.creditTiming == .atOnce ? "Now, at level 1" : "Held until level \(heldLevel)")
        }
        .choiceButton()
        .accessibilityIdentifier("credit-timing")
    }

    /// The level a held credit waits for: the adventure's lowest, or a pregen's level when higher.
    private var heldLevel: Int {
        let lowest = AdventureClassifier.levelRange(of: progress.session.adventure)?.lowest ?? 1
        return max(progress.pregenLevel ?? lowest, lowest)
    }

    private var timing: Binding<CreditTiming> {
        Binding(
            get: { progress.creditTiming ?? .held },
            set: { timing in
                let key = progress.session.keyWithinCharacter
                store.update(record.id) { $0.wealth.setCreditTiming(timing, of: key) }
            })
    }
}

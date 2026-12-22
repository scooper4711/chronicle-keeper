import ChronicleKeeperKit
import SwiftUI

/// Who played the session: the character, or a pregen of one of the adventure's levels (R2.13). The credit of a
/// pregen's Chronicle waits for the character to reach the pregen's level, unless the character is at 1st level.
struct PlayedAsMenu: View {
    let progress: SessionProgress
    let record: CharacterRecord
    let store: CharacterStore

    private var key: String { progress.session.keyWithinCharacter }

    var body: some View {
        if let range = AdventureClassifier.levelRange(of: progress.session.adventure) {
            Menu {
                Picker("Played As", selection: pregenLevel) {
                    Text("This Character").tag(Int?.none)
                    ForEach(range.lowest...range.highest, id: \.self) { level in
                        Text("A Level \(level) Pregen").tag(Int?.some(level))
                    }
                }
                .pickerStyle(.inline)
            } label: {
                Text(progress.pregenLevel.map { "A level \($0) pregen" } ?? "This character")
            }
            .fixedSize()
            .accessibilityIdentifier("played-as")
        }
    }

    private var pregenLevel: Binding<Int?> {
        Binding(
            get: { progress.pregenLevel },
            set: { level in
                let key = key
                store.update(record.id) { $0.wealth.pregenLevels[key] = level }
            })
    }
}

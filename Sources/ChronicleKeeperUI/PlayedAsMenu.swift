import ChronicleKeeperKit
import PaintedSkins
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
                ChoiceLabel(progress.pregenLevel.map { "A level \($0) pregen" } ?? "This character")
            }
            .choiceButton()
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

/// The label of a fact's menu: the value and, on the iPad and iPhone, the up and down chevron of a menu. The Mac
/// draws its own arrow.
struct ChoiceLabel: View {
    private let value: String

    init(_ value: String) { self.value = value }

    var body: some View {
        HStack(spacing: 6) {
            Text(value)
            MenuChevron().accessibilityHidden(true)
        }
    }
}

extension View {
    /// A fact the user can change, as a button like the Chronicle Sheet's menu on the same page (#264). Between
    /// facts that can't be changed, a menu's plain text reads as one of them.
    func choiceButton() -> some View {
        menuStyle(.button).buttonStyle(.bordered).fixedSize()
    }
}

import PaintedSkins
import SwiftUI

/// How the adventures are ordered: the system's segmented control in Flat, two painted buttons in a painted skin, the
/// chosen one in the primary face (R12.9).
struct SortChoice: View {
    @Binding var sort: AdventureSort
    let width: CGFloat
    @Environment(\.skin) private var skin

    var body: some View {
        if skin.id == .flat {
            Picker("Sort", selection: $sort) {
                ForEach(AdventureSort.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: width)
        } else {
            HStack(spacing: 4) {
                ForEach(AdventureSort.allCases) { option in
                    Button(option.displayName) { sort = option }
                        .skinButton(sort == option ? .primary : .plain) { $0 }
                        .accessibilityAddTraits(sort == option ? .isSelected : [])
                }
            }
            .controlSize(.small)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Sort")
        }
    }
}

import PaintedSkins
import SwiftUI

/// How the adventures are ordered: the system's segmented control in Flat, two painted buttons in a painted skin, the
/// chosen one in the primary face (R12.9). The painted ones are one above the other where there is little room, as on a
/// phone, and never break their words (#273).
struct SortChoice: View {
    @Binding var sort: AdventureSort
    let width: CGFloat
    let isStacked: Bool
    @Environment(\.skin) private var skin

    var body: some View {
        if skin.id == .flat {
            Picker("Sort", selection: $sort) {
                ForEach(AdventureSort.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: width)
        } else {
            layout {
                ForEach(AdventureSort.allCases) { option in
                    Button { sort = option } label: {
                        Text(option.displayName).lineLimit(1).frame(maxWidth: isStacked ? .infinity : nil)
                    }
                    .skinButton(sort == option ? .primary : .plain) { $0 }
                    .accessibilityAddTraits(sort == option ? .isSelected : [])
                }
            }
            .fixedSize()
            .controlSize(.small)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Sort")
        }
    }

    private var layout: AnyLayout {
        isStacked ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
    }
}

import SwiftUI

/// A page's sections in two columns where the page is wide enough for both, else in one, the first column's sections
/// first (R12.10). A style never moves things, so Flat and Painted lay out alike.
struct PageColumns<Primary: View, Secondary: View>: View {
    let spacing: CGFloat
    let primary: Primary
    let secondary: Secondary
    @State private var width: CGFloat = 0

    init(spacing: CGFloat, @ViewBuilder primary: () -> Primary, @ViewBuilder secondary: () -> Secondary) {
        self.spacing = spacing
        self.primary = primary()
        self.secondary = secondary()
    }

    /// One tree of views whichever the layout, so crossing the width keeps every section's state: a purchase being
    /// typed, an open popover or picker. Stacked, the two columns read as one, as the second is never empty.
    var body: some View {
        let split = Self.split(forWidth: width, spacing: spacing)
        let layout = split == nil
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: .top, spacing: spacing))
        layout {
            column { primary }.frame(width: split?.primary, alignment: .leading)
            column { secondary }.frame(width: split?.secondary, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// The columns' widths, or nil below the narrowest page two columns fit on. The second column gets three
    /// eighths, as the ledger and boons need less room than the adventures.
    static func split(forWidth width: CGFloat, spacing: CGFloat) -> (primary: CGFloat, secondary: CGFloat)? {
        guard width >= minimumWidth else { return nil }
        let secondary = ((width - spacing) * 3 / 8).rounded(.down)
        return (width - spacing - secondary, secondary)
    }

    /// The narrowest page in two columns: each column wide enough for a section's full form, not its narrow one.
    static var minimumWidth: CGFloat { 1000 }

    private func column(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: spacing) { content() }
    }
}

import SwiftUI

/// Lays its parts out side by side, and one under the other at the accessibility text sizes, where they don't fit
/// beside each other on an iPhone (#229). It is one view in either arrangement, so an open sheet or a field being
/// typed in survives a change of the text size.
struct LargeTextStack<Content: View>: View {
    var spacing: CGFloat = 12
    var alignment = VerticalAlignment.center
    @ViewBuilder let content: () -> Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout { content() }
    }
}

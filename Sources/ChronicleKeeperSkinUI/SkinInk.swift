import PaintedSkins
import SwiftUI

extension View {
    /// Small, secondary text: the face's own quiet ink, as half of a painted ink isn't readable.
    package func quiet() -> some View {
        skinInk(.secondary) { $0.foregroundStyle(.secondary) }
    }

    /// Text that says something is wrong, or may be.
    package func alerting(_ flat: Color) -> some View {
        modifier(AlertingInk(flat: flat))
    }

    /// A part of the page in its edge, with room for it. Flat has neither.
    package func edged(_ edge: SkinEdge) -> some View {
        modifier(Edged(edge: edge))
    }
}

private struct AlertingInk: ViewModifier {
    let flat: Color
    @Environment(\.skin) private var skin
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.foregroundStyle(color)
    }

    /// Dark on paper and light on metal, at 4.5:1 or better on both.
    private var color: Color {
        guard skin.id != .flat else { return flat }
        return scheme == .light ? Color(red: 0.48, green: 0.07, blue: 0.04) : Color(red: 1, green: 0.64, blue: 0.5)
    }
}

/// A field to type in: painted, a box in the skin; flat, the system's.
package struct SkinnedField: ViewModifier {
    package init() {}

    @Environment(\.skin) private var skin

    package func body(content: Content) -> some View {
        if skin.id == .flat {
            content.textFieldStyle(.roundedBorder)
        } else {
            content.textFieldStyle(.plain)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .skinFace(.field) { $0 }
        }
    }
}

private struct Edged: ViewModifier {
    let edge: SkinEdge
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        if skin.id == .flat {
            content
        } else {
            content
                .skinEdgePadding(edge)
                .skinEdge(edge) { $0 }
        }
    }
}

extension Color {
    /// The color of a repeat no Replay covers: a warning, as it counts once a Replay does (R2.12).
    package static let duplicate = Color.orange
}

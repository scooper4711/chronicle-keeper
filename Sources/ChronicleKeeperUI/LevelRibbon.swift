import PaintedSkins
import SwiftUI

/// The level's ribbon hangs over the top of the header's frame. The frame is painted over whatever the header holds,
/// so the header only keeps the ribbon's place, and the ribbon is drawn above the framed header, in that place.
struct LevelRibbonPlace: View {
    let level: Int

    var body: some View {
        SkinLevel(level) { EmptyView() }
            .hidden()
            .anchorPreference(key: LevelRibbonBounds.self, value: .bounds) { $0 }
    }
}

extension View {
    /// Draws the level's ribbon where the `LevelRibbonPlace` inside this view is, over this view's frame.
    func levelRibbon(_ level: Int) -> some View {
        overlayPreferenceValue(LevelRibbonBounds.self) { bounds in
            GeometryReader { proxy in
                if let bounds {
                    let rect = proxy[bounds]
                    SkinLevel(level) { EmptyView() }
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX, y: rect.minY)
                }
            }
        }
    }
}

private struct LevelRibbonBounds: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

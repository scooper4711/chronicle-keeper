import PaintedSkins
import SwiftUI

extension View {
    /// For an ordinary button at the foot of a Mac's sheet, such as Cancel. The sheet takes the dark toolbar of the
    /// painted window it covers over, but not its ground, so on a light screen the button would be white on white.
    /// `systemLook()` on the sheet doesn't reach it. The main button isn't affected, and iOS has no such foot.
    package func readableAtSheetFoot() -> some View {
        #if os(macOS)
        modifier(SheetFootButton())
        #else
        self
        #endif
    }
}

#if os(macOS)
private struct SheetFootButton: ViewModifier {
    @Environment(\.deviceColorScheme) private var deviceScheme
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .buttonStyle(.bordered)
            .foregroundStyle(Color.primary)
            .environment(\.colorScheme, deviceScheme ?? scheme)
    }
}
#endif

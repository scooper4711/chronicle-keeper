import SwiftUI

/// Whether a row has something open that belongs to it: the scanner, the file picker, the confirmation of a sheet or
/// a question. It goes away with the row, and what was typed in it too, so the adventures table doesn't change its
/// layout meanwhile (R12.11).
private struct RowPresentation: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

extension View {
    /// Tells the table above that this view presents something. It adds to what the views inside it say.
    func presentsFromRow(_ isPresenting: Bool) -> some View {
        transformPreference(RowPresentation.self) { $0 = $0 || isPresenting }
    }

    /// Keeps `isPresenting` true while a view inside presents something.
    func onRowPresentation(_ isPresenting: Binding<Bool>) -> some View {
        onPreferenceChange(RowPresentation.self) { isPresenting.wrappedValue = $0 }
    }
}

/// Keeps a spreadsheet from running a text as a formula, for cells that hold what somebody typed (names, titles,
/// notes). Such a text gets an apostrophe in front, which comes off again on reading.
public enum FormulaGuard {
    private static let starts: Set<Unicode.Scalar> = ["=", "+", "-", "@", "\t", "\r"]

    public static func guarded(_ text: String) -> String {
        isRisky(text) ? "'" + text : text
    }

    public static func unguarded(_ cell: String) -> String {
        cell.hasPrefix("'") && isRisky(cell) ? String(cell.dropFirst()) : cell
    }

    /// Apostrophes before the sign count as part of it, so a text that had one of its own gets it back.
    private static func isRisky(_ text: String) -> Bool {
        text.unicodeScalars.first { $0 != "'" }.map(starts.contains) ?? false
    }
}

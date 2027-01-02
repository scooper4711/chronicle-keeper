import Foundation

/// Names as people type them, made equal: whatever the case and the spaces, with straight or curly apostrophes.
enum PlainText {
    static func of(_ text: String) -> String {
        text.lowercased().replacing(/[\u{2018}\u{2019}\u{02BC}]/, with: "'").split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// The same for an item: "Healing Potion (Minor)" is the "Minor Healing Potion" too.
    static func ofItem(_ name: String) -> String {
        let plain = of(name)
        guard let match = plain.wholeMatch(of: /(.+?) ?\(([^()]+)\)/) else { return plain }
        return "\(match.2) \(match.1)"
    }
}

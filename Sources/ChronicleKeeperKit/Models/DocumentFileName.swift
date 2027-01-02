import Foundation

/// A name that is safe as a file or folder name on the Mac, iPad and iPhone. Shared by `BoonLibrary` and
/// `ChronicleLibrary`, the two PDF libraries kept in the same iCloud Documents folder.
public enum DocumentFileName {
    static let longest = 120

    public static func of(_ name: String) -> String {
        let cleaned = name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        return cleaned.isEmpty ? "File" : String(cleaned.prefix(longest))
    }

    /// Whether a name that was stored, synced or read from a file is a plain name below its folder, `parts` deep: the
    /// app makes a path of it, and moves or deletes what is there. What `of` gives is plain, except a name so long that
    /// it was cut right after a space or a period; the app's own numbers and IDs are far shorter.
    public static func isPlain(_ name: String, parts: Int = 1) -> Bool {
        let names = name.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        return names.count == parts && names.allSatisfy { of($0) == $0 }
            && !name.unicodeScalars.contains { $0 == "\\" || $0.properties.generalCategory == .control }
    }

    /// `of(name)` for a file whose extension says what it is, unless cleaning or cutting would lose that extension
    /// (a name past 120 characters, " .pdf", "sheet.pdf/", #137): then the cleaned stem, cut so the extension
    /// fits, and the extension. A name `of` keeps whole is unchanged, so a file already saved keeps its name.
    public static func keepingExtension(_ name: String) -> String {
        let whole = of(name)
        let pathExtension = (name as NSString).pathExtension
        guard !pathExtension.isEmpty,
              (whole as NSString).pathExtension.lowercased() != pathExtension.lowercased() else { return whole }
        let stem = of((name as NSString).deletingPathExtension)
        return String(stem.prefix(max(0, longest - pathExtension.count - 1))) + "." + pathExtension
    }
}

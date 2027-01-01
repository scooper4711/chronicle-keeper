import ChronicleKeeperKit
import Foundation

/// A character sheet kept as a file (R3.3, #82): a PDF, or a Foundry VTT export in JSON. A file is a snapshot of the
/// character, so it shows when it was added. Chronicle Keeper is the record: it never takes its data from the file.
public struct CharacterSheetFile: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case pdf
        case foundryExport

        /// What a file of this name is, by its extension; nil for any other file.
        public init?(fileName: String) {
            switch (fileName as NSString).pathExtension.lowercased() {
            case "pdf": self = .pdf
            case "json": self = .foundryExport
            default: return nil
            }
        }

        public var displayName: String {
            switch self {
            case .pdf: "PDF"
            case .foundryExport: "Foundry export"
            }
        }
    }

    /// Where it is, as a file of its own name, also while iCloud hasn't brought it to this device.
    public let url: URL
    public let kind: Kind
    /// When it was added; nil when the file doesn't say, as one iCloud hasn't brought down yet may not.
    public let addedAt: Date?

    public var name: String { url.lastPathComponent }
}

/// A character sheet link's site, as the row names it: "Pathbuilder", "Demiplane", or the site's own address.
public enum CharacterSheetSite {
    public static func name(of url: URL) -> String {
        let host = (url.host ?? "").lowercased().replacingOccurrences(of: "www.", with: "")
        if host.contains("pathbuilder") { return "Pathbuilder" }
        if host.contains("demiplane") { return "Demiplane" }
        if host.contains("forge-vtt") || host.contains("foundry") { return "Foundry" }
        return host.isEmpty ? url.lastPathComponent : host
    }
}

/// Each character's sheet file, in a folder of its own beside the character's chronicle sheets:
/// "123456-2001/Character Sheet/<its name>". The file itself is the record, so it syncs through iCloud Drive as the
/// chronicle sheets do, and an older version of the app, which saves the character's settings without knowing of
/// it, can't erase it.
extension ChronicleLibrary {
    static let characterSheetFolderName = "Character Sheet"

    public func characterSheetFolder(characterNumber: String) -> URL {
        folder.appendingPathComponent(DocumentFileName.of(characterNumber), isDirectory: true)
            .appendingPathComponent(Self.characterSheetFolderName, isDirectory: true)
    }

    /// The character's sheet file; nil when it has none. Of several, as when two devices each added one, the one
    /// added last.
    public func characterSheet(characterNumber: String) -> CharacterSheetFile? {
        let folder = characterSheetFolder(characterNumber: characterNumber)
        let files = listing(folder).compactMap { item -> CharacterSheetFile? in
            let name = Self.ownName(of: item)
            guard let kind = CharacterSheetFile.Kind(fileName: name) else { return nil }
            let added = try? item.resourceValues(forKeys: [.creationDateKey]).creationDate
            return CharacterSheetFile(url: folder.appendingPathComponent(name), kind: kind, addedAt: added)
        }
        return files.max { ($0.addedAt ?? .distantPast, $1.name) < ($1.addedAt ?? .distantPast, $0.name) }
    }

    /// Keeps a file as the character's sheet, in place of the one it had. Throws for a file that is neither a PDF
    /// nor a JSON export.
    @discardableResult
    public func saveCharacterSheet(_ data: Data, named name: String, characterNumber: String) throws
        -> CharacterSheetFile {
        let operation = "Keeping the character sheet \(name)"
        guard let kind = CharacterSheetFile.Kind(fileName: name) else {
            throw RepositoryError(operation: operation, failure: "it is neither a PDF nor a Foundry export (JSON)")
        }
        let folder = characterSheetFolder(characterNumber: characterNumber)
        let url = folder.appendingPathComponent(DocumentFileName.keepingExtension(name))
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try coordinatedWrite(data, to: url)
        } catch {
            throw RepositoryError(operation: operation, failure: error.localizedDescription)
        }
        let kept = Self.savedName(url.lastPathComponent, among: listing(folder).map(Self.ownName))
        for item in listing(folder) where Self.ownName(of: item) != kept {
            try? FileManager.default.removeItem(at: item)
        }
        return CharacterSheetFile(url: folder.appendingPathComponent(kept), kind: kind, addedAt: Date())
    }

    /// Removes the character's sheet file, if it has one.
    public func removeCharacterSheet(characterNumber: String) throws {
        let folder = characterSheetFolder(characterNumber: characterNumber)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        do {
            try FileManager.default.removeItem(at: folder)
        } catch {
            throw RepositoryError(operation: "Removing the character sheet", failure: error.localizedDescription)
        }
    }

    /// A folder's files, iCloud's placeholders included; none when it can't be read.
    private func listing(_ folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey]))
            ?? []
    }

    /// The name the folder gives a file just saved as `name`. The Mac's file system ignores case and how an accent
    /// is composed, so writing "valeria.PDF" over "Valeria.pdf" keeps the old spelling; on a volume that keeps them
    /// apart, both are listed and the exact one is the new file.
    private static func savedName(_ name: String, among names: [String]) -> String {
        if names.contains(name) { return name }
        let wanted = name.precomposedStringWithCanonicalMapping
        return names.first {
            $0.precomposedStringWithCanonicalMapping.caseInsensitiveCompare(wanted) == .orderedSame
        } ?? name
    }

    /// The file's own name, also for iCloud's ".name.icloud" placeholder of one.
    private static func ownName(of item: URL) -> String {
        let name = item.lastPathComponent
        guard name.hasPrefix("."), name.hasSuffix(".icloud") else { return name }
        return String(name.dropFirst().dropLast(".icloud".count))
    }
}
